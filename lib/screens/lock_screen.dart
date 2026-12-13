import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../cloud_sync.dart';
import '../l10n.dart';
import '../store.dart';
import '../widgets.dart';

const _salt = 'usta-defteri::';

String hashPin(String pin) => sha256.convert(utf8.encode('$_salt$pin')).toString();

/// Uygulamanın ÜSTÜNE kilit katmanı koyar (MaterialApp.builder içinde kullanılır).
/// Alttaki uygulama hiç kapatılmaz: açık ekran, yazılan metin, sohbet olduğu gibi kalır.
/// Kilit; açılışta ve ayarlardaki süreden uzun arka planda kalınca devreye girer.
/// Parmak izi penceresi ve kısa uygulama geçişleri kilidi tetiklemez.
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});

  /// Kamera, dosya seçici, Google hesabı gibi dış ekranlar açılırken çağrılabilir.
  static bool suspended = false;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _locked = true;
  DateTime? _pausedAt;
  int _lockId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_locked || LockScreen.authenticating || LockGate.suspended) return;
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final p = _pausedAt;
      _pausedAt = null;
      if (_locked || p == null) return;
      final s = context.read<AppStore>().settings;
      final away = DateTime.now().difference(p);
      if (away >= Duration(minutes: s.lockTimeoutMin) && (s.lockTimeoutMin > 0 || away > const Duration(seconds: 3))) {
        setState(() {
          _locked = true;
          _lockId++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppStore>().settings;
    final show = s.lockEnabled && s.pinHash.isNotEmpty && _locked;
    return Stack(
      children: [
        // Kilitliyken alttaki ekran erişilemez ve ekran okuyucuya kapalı
        ExcludeSemantics(excluding: show, child: AbsorbPointer(absorbing: show, child: widget.child)),
        if (show)
          Positioned.fill(
            child: Overlay(
              key: ValueKey(_lockId),
              initialEntries: [
                OverlayEntry(builder: (_) => LockScreen(onUnlocked: () => setState(() => _locked = false))),
              ],
            ),
          ),
      ],
    );
  }
}

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  /// Parmak izi penceresi açıkken uygulama "arka plana geçti" sayılmasın.
  static bool authenticating = false;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> with WidgetsBindingObserver {
  String _pin = '';
  bool _error = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kilit ekranı açıkken uygulamaya geri dönülünce parmak izini yeniden sor
    if (state == AppLifecycleState.resumed && !LockScreen.authenticating) {
      Future.delayed(const Duration(milliseconds: 300), _biometric);
    }
  }

  Future<void> _biometric() async {
    if (!mounted || LockScreen.authenticating) return;
    final store = context.read<AppStore>();
    if (!store.settings.lockBiometric) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    LockScreen.authenticating = true;
    try {
      final auth = LocalAuthentication();
      final can = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      if (!can || !mounted) return;
      final ok = await auth.authenticate(localizedReason: context.l.t('unlockReason'));
      if (ok && mounted) widget.onUnlocked();
    } catch (_) {
      // Parmak izi yoksa ya da iptal edildiyse PIN ile devam edilir.
    } finally {
      // Pencere kapanırken gelen "devam" olayını yok saymak için kısa bekleme
      Future.delayed(const Duration(milliseconds: 800), () => LockScreen.authenticating = false);
    }
  }

  String? _resetMsg;
  bool _resetting = false;

  /// PIN unutuldu: bulutta giriş yapılmış Google hesabıyla doğrulanınca kilit kapatılır.
  Future<void> _forgotPin() async {
    final l = context.l;
    final sync = CloudSync.instance;
    final email = sync.user?.email;
    if (email == null) {
      setState(() => _resetMsg = l.t('pinResetNoCloud'));
      return;
    }
    setState(() {
      _resetting = true;
      _resetMsg = null;
    });
    LockScreen.authenticating = true; // hesap seçici açılırken kilit yeniden tetiklenmesin
    try {
      final ok = await sync.verifyGoogleAccount();
      if (!mounted) return;
      if (ok) {
        final store = context.read<AppStore>();
        store.settings
          ..lockEnabled = false
          ..pinHash = '';
        store.saveSettings();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l.t('pinResetDone'))));
        widget.onUnlocked();
      } else {
        setState(() => _resetMsg = l.t('pinResetWrongAccount', {'email': email}));
      }
    } catch (e) {
      if (mounted) setState(() => _resetMsg = '${l.t('pinResetFailed')} ($e)');
    } finally {
      if (mounted) setState(() => _resetting = false);
      Future.delayed(const Duration(milliseconds: 800), () => LockScreen.authenticating = false);
    }
  }

  void _press(String d) {
    if (_pin.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = false;
    });
    final store = context.read<AppStore>();
    if (_pin.length >= 4 && hashPin(_pin) == store.settings.pinHash) {
      widget.onUnlocked();
    } else if (_pin.length == 6) {
      HapticFeedback.heavyImpact();
      setState(() {
        _pin = '';
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final s = context.read<AppStore>().settings;
    Widget key(String label, {IconData? icon, VoidCallback? onTap}) => Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: 74,
            height: 74,
            child: FilledButton(
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                padding: EdgeInsets.zero,
              ),
              onPressed: onTap ?? () => _press(label),
              child: icon != null
                  ? Icon(icon, size: 28)
                  : Text(label, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500)),
            ),
          ),
        );

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, color: Colors.white, size: 44),
              const SizedBox(height: 12),
              Text(s.businessName.isEmpty ? l.t('appName') : s.businessName,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(_error ? l.t('wrongPin') : l.t('enterPin'),
                  style: TextStyle(color: _error ? AppColors.amber : Colors.white70)),
              const SizedBox(height: 20),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  6,
                  (i) => Container(
                    margin: const EdgeInsets.all(6),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? AppColors.amber : Colors.white24,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              for (final row in [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(mainAxisSize: MainAxisSize.min, children: row.map((d) => key(d)).toList()),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  s.lockBiometric
                      ? key('', icon: Icons.fingerprint, onTap: _biometric)
                      : const SizedBox(width: 90),
                  key('0'),
                  key('', icon: Icons.backspace_outlined, onTap: () {
                    if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
                  }),
                ],
              ),
              const SizedBox(height: 8),
              _resetting
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                    )
                  : TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.white70),
                      onPressed: _forgotPin,
                      icon: const Icon(Icons.help_outline, size: 18),
                      label: Text(l.t('forgotPin')),
                    ),
              if (_resetMsg != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                  child: Text(_resetMsg!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.amber)),
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

/// Ayarlar'dan PIN belirleme (iki kez girilir).
Future<void> setupPin(BuildContext context) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final a = TextEditingController();
  final b = TextEditingController();
  String? err;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        icon: const Icon(Icons.lock_outline, size: 36),
        title: Text(l.t('setPin')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.t('setPinHint')),
            const SizedBox(height: 12),
            TextField(
              controller: a,
              autofocus: true,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: l.t('newPin')),
            ),
            TextField(
              controller: b,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: l.t('repeatPin'), errorText: err),
            ),
          ],
        ),
        actions: [
          TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
          FilledButton.icon(
            onPressed: () {
              if (a.text.length < 4) {
                setD(() => err = l.t('pinTooShort'));
              } else if (a.text != b.text) {
                setD(() => err = l.t('pinMismatch'));
              } else {
                Navigator.pop(ctx, true);
              }
            },
            icon: const Icon(Icons.check),
            label: Text(l.t('save')),
          ),
        ],
      ),
    ),
  );
  if (ok == true) {
    store.settings
      ..pinHash = hashPin(a.text)
      ..lockEnabled = true;
    store.saveSettings();
    if (context.mounted) showSnack(context, l.t('lockOn'));
  }
}
