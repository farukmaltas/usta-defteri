import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';
import 'models.dart';
import 'utils.dart';

String statusLabel(L10n l, JobStatus s) => switch (s) {
      JobStatus.quote => l.t('statusQuote'),
      JobStatus.inProgress => l.t('statusInProgress'),
      JobStatus.waiting => l.t('statusWaiting'),
      JobStatus.postponed => l.t('statusPostponed'),
      JobStatus.done => l.t('statusDone'),
      JobStatus.cancelled => l.t('statusCancelled'),
    };

Color statusColor(JobStatus s) => switch (s) {
      JobStatus.quote => Colors.orange.shade700,
      JobStatus.inProgress => Colors.blue.shade700,
      JobStatus.waiting => Colors.purple.shade400,
      JobStatus.postponed => Colors.blueGrey.shade500,
      JobStatus.done => Colors.green.shade700,
      JobStatus.cancelled => Colors.red.shade400,
    };

class StatusChip extends StatelessWidget {
  final JobStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(statusLabel(context.l, status), style: TextStyle(color: c, fontSize: 12)),
    );
  }
}

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;
  /// Verilirse kart renk geçişli dolgu ile çizilir (beyaz yazı, sağda büyük ikon).
  final List<Color>? gradient;
  const StatCard({super.key, required this.label, required this.value, required this.icon, this.color, this.onTap, this.gradient});

  Widget _gradientCard(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gradient!),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(value,
                              style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 28),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (gradient != null) return _gradientCard(context);
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: (color ?? theme.colorScheme.primary).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: color ?? theme.colorScheme.primary),
              ),
              const Spacer(),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.outline),
            ]),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            ),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Küçük geliştirici imzası: "Cyber Yazılım • www.cyberyazilim.tr"
class CyberCredit extends StatelessWidget {
  const CyberCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outline;
    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          try {
            await launchUrl(Uri.parse('https://www.cyberyazilim.tr'), mode: LaunchMode.externalApplication);
          } catch (_) {}
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.code, size: 14, color: color),
              const SizedBox(width: 6),
              Text('Cyber Yazılım • www.cyberyazilim.tr', style: TextStyle(fontSize: 11, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uygulamanın kurumsal renkleri.
class AppColors {
  static const navy = Color(0xFF1B365D);
  static const amber = Color(0xFFF2A541);
  static const green = Color(0xFF1E9E61);
  static const whatsapp = Color(0xFF25D366);
  static const teal = Color(0xFF00897B);
  static const orange = Color(0xFFE0820B);
  static const purple = Color(0xFF6A4FB3);
  static const red = Color(0xFFD64545);
  static const blue = Color(0xFF2F6FD6);

  // Özet kartları için renk geçişleri
  static const gBlue = [Color(0xFF0D47A1), Color(0xFF1E88E5)];
  static const gPurplePink = [Color(0xFF7B3F8F), Color(0xFFEF5A6F)];
  static const gGreen = [Color(0xFF137A3A), Color(0xFF34C96A)];
  static const gIndigo = [Color(0xFF5B6EE1), Color(0xFF7B4BC4)];
  static const gGreenGold = [Color(0xFF1E5A3C), Color(0xFFD4B93A)];
  static const gViolet = [Color(0xFFB53BD6), Color(0xFF8446C2)];
}

/// Lacivert üst çubuktaki yazılı butonlar için beyaz stil.
ButtonStyle appBarButtonStyle() => TextButton.styleFrom(foregroundColor: Colors.white);

/// Menü satırları için renkli kare ikon.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  const IconBadge(this.icon, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: Colors.white, size: 20),
    );
  }
}

/// Koyu tema zemini: üstten bulut gibi yayılan lacivert-mavi ışıma, aşağıda siyaha karışır.
class DarkBackdrop extends StatelessWidget {
  final Widget child;
  const DarkBackdrop({super.key, required this.child});

  static const _glows = [
    // (merkez x, merkez y, yarıçap, renk)
    (0.0, -1.3, 1.45, Color(0xCC1D4373)),
    (-0.8, -1.0, 0.95, Color(0x993468A8)),
    (0.85, -0.9, 0.85, Color(0x88295A92)),
    (0.05, -0.55, 0.7, Color(0x44406FB0)),
  ];

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFF05070A))),
        for (final g in _glows)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(g.$1, g.$2),
                  radius: g.$3,
                  colors: [g.$4, g.$4.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        Positioned.fill(child: child),
      ],
    );
  }
}

/// Her sayfanın arkasına koyu zemini koyar; böylece geçişlerde sayfalar üst üste görünmez.
class BackdropPageTransitions extends PageTransitionsBuilder {
  const BackdropPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return const ZoomPageTransitionsBuilder()
        .buildTransitions(route, context, animation, secondaryAnimation, DarkBackdrop(child: child));
  }
}

String unitLabel(L10n l, String unit) => l.t('unit_$unit');

/// "12 m", "1 adet" gibi.
String qtyWithUnit(L10n l, double qty, String unit) => '${formatQty(qty)} ${unitLabel(l, unit)}';

const vatRates = <double>[0, 1, 10, 20];

/// Ara toplam, iskonto, KDV ve genel toplam satırları.
List<(String, double, bool)> totalLines(Job job, L10n l) {
  final lines = <(String, double, bool)>[
    (l.t('materialsTotal'), job.materialsTotal, false),
    (l.t('labor'), job.laborCost, false),
  ];
  if (job.discount > 0) {
    lines.add((l.t('subtotal'), job.subtotal, false));
    lines.add((l.t('discount'), -job.discount, false));
  }
  if (job.vatRate > 0) {
    final label = '${l.t('vatLine', {'rate': formatQty(job.vatRate)})}${job.vatIncluded ? ' ${l.t('vatIncludedNote')}' : ''}';
    lines.add((label, job.vatAmount, false));
  }
  lines.add((l.t('total'), job.total, true));
  return lines;
}

class TotalsCard extends StatelessWidget {
  final Job job;
  final AppSettings settings;
  const TotalsCard({super.key, required this.job, required this.settings});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: totalLines(job, l).map((e) {
            final style = e.$3
                ? theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)
                : theme.textTheme.bodyMedium;
            return Padding(
              padding: EdgeInsets.only(top: e.$3 ? 8 : 2),
              child: Row(children: [
                Expanded(child: Text(e.$1, style: style)),
                Text(formatMoney(e.$2, settings), style: style),
              ]),
            );
          }).toList(),
        ),
      ),
    );
  }
}

IconData paymentMethodIcon(String m) => switch (m) {
      'cash' => Icons.payments_outlined,
      'transfer' => Icons.account_balance_outlined,
      'card' => Icons.credit_card,
      _ => Icons.more_horiz,
    };

/// Küçük renkli bilgi etiketi (vade, garanti, fatura).
class InfoPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const InfoPill({super.key, required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

const warrantyOptions = [0, 3, 6, 12, 24, 36];

String warrantyLabel(L10n l, int months) {
  if (months == 0) return l.t('noWarranty');
  if (months % 12 == 0) return l.t('years', {'n': '${months ~/ 12}'});
  return l.t('months', {'n': '$months'});
}
