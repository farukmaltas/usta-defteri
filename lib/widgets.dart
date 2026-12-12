import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';
import 'models.dart';

String statusLabel(L10n l, JobStatus s) => switch (s) {
      JobStatus.quote => l.t('statusQuote'),
      JobStatus.inProgress => l.t('statusInProgress'),
      JobStatus.done => l.t('statusDone'),
    };

Color statusColor(JobStatus s) => switch (s) {
      JobStatus.quote => Colors.orange.shade700,
      JobStatus.inProgress => Colors.blue.shade700,
      JobStatus.done => Colors.green.shade700,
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
  const StatCard({super.key, required this.label, required this.value, required this.icon, this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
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
