import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../store.dart';
import '../trades.dart';
import '../widgets.dart';

/// İlk açılış: 3 adım (meslek → işletme → hazır). Her adım atlanabilir.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _step = 0;
  String _trade = '';
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    _page.animateToPage(step, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  void _finish() {
    final store = context.read<AppStore>();
    final s = store.settings;
    if (_trade.isNotEmpty) s.trade = _trade;
    if (_name.text.trim().isNotEmpty) s.businessName = _name.text.trim();
    if (_phone.text.trim().isNotEmpty) s.phone = _phone.text.trim();
    s.onboarded = true;
    store.saveSettings();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final lang = context.read<AppStore>().settings.languageCode;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            // İlerleme noktaları
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: i == _step ? 24 : 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: i <= _step ? AppColors.amber : theme.dividerColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                const Spacer(),
                TextButton(onPressed: _finish, child: Text(l.t('obSkipAll'))),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  // 1) Meslek
                  ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(l.t('obWelcome'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(l.t('obTradeQ'), style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(l.t('obTradeHint'), style: theme.textTheme.bodySmall),
                      const SizedBox(height: 16),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.6,
                        children: [
                          for (final t in trades)
                            _TradeTile(
                              trade: t,
                              lang: lang,
                              selected: _trade == t.id,
                              onTap: () => setState(() => _trade = t.id),
                            ),
                        ],
                      ),
                    ],
                  ),
                  // 2) İşletme
                  ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(l.t('obBusinessQ'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(l.t('obBusinessHint')),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(labelText: l.t('businessName'), prefixIcon: const Icon(Icons.storefront_outlined)),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(labelText: l.t('phone'), prefixIcon: const Icon(Icons.phone_outlined)),
                      ),
                      const SizedBox(height: 8),
                      Text(l.t('obBusinessLater'), style: theme.textTheme.bodySmall),
                    ],
                  ),
                  // 3) Hazır
                  ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(l.t('obReady'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      _Tip(Icons.flash_on, AppColors.orange, l.t('obTip1')),
                      _Tip(Icons.smart_toy_outlined, AppColors.blue, l.t('obTip2')),
                      _Tip(Icons.payments_outlined, AppColors.green, l.t('obTip3')),
                      _Tip(Icons.cloud_outlined, AppColors.teal, l.t('obTip4')),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(children: [
                if (_step > 0)
                  TextButton.icon(onPressed: () => _go(_step - 1), icon: const Icon(Icons.arrow_back), label: Text(l.t('back'))),
                const Spacer(),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
                  onPressed: _step < 2 ? () => _go(_step + 1) : _finish,
                  icon: Icon(_step < 2 ? Icons.arrow_forward : Icons.check),
                  label: Text(_step < 2 ? l.t('next') : l.t('obStart')),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TradeTile extends StatelessWidget {
  final Trade trade;
  final String lang;
  final bool selected;
  final VoidCallback onTap;
  const _TradeTile({required this.trade, required this.lang, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? AppColors.amber.withValues(alpha: 0.22) : theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? AppColors.amber : theme.dividerColor, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: [
            Icon(trade.icon, color: selected ? AppColors.orange : null),
            const SizedBox(width: 8),
            Expanded(
              child: Text(trade.label(lang),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Tip(this.icon, this.color, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(icon, color),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
        ]),
      );
}
