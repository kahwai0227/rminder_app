import 'package:flutter/material.dart';

Future<void> showUserGuide(BuildContext context) async {
  await showDialog(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => const _UserGuideDialog(),
  );
}

class _UserGuideDialog extends StatefulWidget {
  const _UserGuideDialog();
  @override
  State<_UserGuideDialog> createState() => _UserGuideDialogState();
}

class _UserGuideDialogState extends State<_UserGuideDialog> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index < _pages.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  void _prev() {
    if (_index > 0) {
      _controller.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<_GuidePage> get _pages => const [
    _GuidePage(
      icon: Icons.account_balance_wallet_rounded,
      title: 'Zero-Based Budget',
      bullets: [
        'Add your income sources and assign every cent a purpose',
        'Track live spending progress across each category',
      ],
    ),
    _GuidePage(
      icon: Icons.receipt_long_rounded,
      title: 'Quick Transactions',
      bullets: [
        'Log expenses, debt payments, and savings in seconds',
        'Filter by category, amount range, or date period',
      ],
    ),
    _GuidePage(
      icon: Icons.savings_rounded,
      title: 'Savings & Sinking Funds',
      bullets: [
        'Build dedicated goals for emergencies or upcoming plans',
        'Contribute toward targets or spend directly from a fund',
      ],
    ),
    _GuidePage(
      icon: Icons.credit_card_rounded,
      title: 'Debt & Liabilities',
      bullets: [
        'Monitor balances and monthly minimum payments',
        'Log extra payments to pay off debt faster',
      ],
    ),
    _GuidePage(
      icon: Icons.pie_chart_rounded,
      title: 'Reports & Periods',
      bullets: [
        'Review allocation charts and multi-period trends',
        'Use the menu to “Close period” when your cycle ends',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Welcome to RMinder'),
          Text(
            '${_index + 1}/${_pages.length}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        height: 310,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                onPageChanged: (i) => setState(() => _index = i),
                itemCount: _pages.length,
                itemBuilder: (ctx, i) => _GuidePageView(page: _pages[i]),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_pages.length, (i) {
                final active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: active ? 22 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: active
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                  ),
                );
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _index == 0 ? null : _prev,
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: _next,
          child: Text(_index == _pages.length - 1 ? 'Get Started' : 'Next'),
        ),
      ],
    );
  }
}

class _GuidePage {
  final IconData icon;
  final String title;
  final List<String> bullets;
  const _GuidePage({
    required this.icon,
    required this.title,
    required this.bullets,
  });
}

class _GuidePageView extends StatelessWidget {
  final _GuidePage page;
  const _GuidePageView({required this.page});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(page.icon, size: 38, color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 18),
        Text(
          page.title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 14),
        ...page.bullets.map(
          (b) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
