import 'package:material_ui/material_ui.dart';

import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/page_heading.dart';
import '../accounts/account_page.dart';
import '../dashboard/dashboard_page.dart';
import '../game/add_edit_game_sheet.dart';
import '../library/library_page.dart';
import '../settings/settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  AppStore? _store;
  bool _scheduledInitialDriveSync = false;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = StoreScope.of(context);
    if (!_scheduledInitialDriveSync) {
      _scheduledInitialDriveSync = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _store?.syncFromDriveSilently();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _store?.syncFromDriveSilently();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openAdd() async {
    await showAddEditGameSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    final pages = [
      DashboardPage(onNavigate: _goTo),
      const LibraryPage(),
      const AccountPage(),
      const SettingsPage(),
    ];

    final pageView = PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      onPageChanged: (value) {
        if (value != _index) setState(() => _index = value);
      },
      children: pages,
    );

    return Scaffold(
      backgroundColor: palette.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: _AmbientBackground()),
          if (wide)
            SafeArea(
              child: Row(
                children: [
                  _SideRail(index: _index, onSelect: _goTo, onAdd: _openAdd),
                  Expanded(child: pageView),
                ],
              ),
            )
          else
            pageView,
          if (!wide)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: _BottomNav(
                  index: _index,
                  onSelect: _goTo,
                  onAdd: _openAdd,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AmbientBackground extends StatelessWidget {
  const _AmbientBackground();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: -180,
            right: -130,
            child: Container(
              width: 460,
              height: 460,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    palette.accent.withValues(
                      alpha: palette.isOled ? 0.095 : 0.13,
                    ),
                    palette.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 320,
            left: -180,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    palette.accent2.withValues(
                      alpha: palette.isOled ? 0.055 : 0.09,
                    ),
                    palette.accent2.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Container(
        height: 66,
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: palette.borderStrong),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: _NavItem(
                key: const ValueKey('nav-home'),
                icon: Icons.auto_awesome_rounded,
                label: 'Home',
                selected: index == 0,
                onTap: () => onSelect(0),
              ),
            ),
            Expanded(
              child: _NavItem(
                key: const ValueKey('nav-library'),
                icon: Icons.grid_view_rounded,
                label: 'Library',
                selected: index == 1,
                onTap: () => onSelect(1),
              ),
            ),
            Expanded(
              child: _AddNavButton(
                key: const ValueKey('nav-add'),
                onTap: onAdd,
              ),
            ),
            Expanded(
              child: _NavItem(
                key: const ValueKey('nav-account'),
                icon: Icons.cloud_sync_rounded,
                label: 'Account',
                selected: index == 2,
                onTap: () => onSelect(2),
              ),
            ),
            Expanded(
              child: _NavItem(
                key: const ValueKey('nav-settings'),
                icon: Icons.tune_rounded,
                label: 'Settings',
                selected: index == 3,
                onTap: () => onSelect(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? palette.accent.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(
              icon,
              size: 20,
              color: selected ? palette.accent : palette.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? palette.textPrimary : palette.textMuted,
              letterSpacing: 0.1,
            ),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}

class _AddNavButton extends StatelessWidget {
  const _AddNavButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: palette.accentGradient,
            boxShadow: [
              BoxShadow(
                color: palette.accent.withValues(alpha: 0.38),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            Icons.add_rounded,
            color: inkOn(palette.accent),
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 88,
      margin: const EdgeInsets.fromLTRB(14, 14, 0, 14),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          const SizedBox(height: 18),
          const BrandMark(size: 36),
          const SizedBox(height: 26),
          _RailItem(
            key: const ValueKey('nav-home'),
            icon: Icons.auto_awesome_rounded,
            label: 'Home',
            selected: index == 0,
            onTap: () => onSelect(0),
          ),
          const SizedBox(height: 8),
          _RailItem(
            key: const ValueKey('nav-library'),
            icon: Icons.grid_view_rounded,
            label: 'Library',
            selected: index == 1,
            onTap: () => onSelect(1),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            key: const ValueKey('nav-add'),
            onTap: onAdd,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: palette.accentGradient,
                boxShadow: [
                  BoxShadow(
                    color: palette.accent.withValues(alpha: 0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(
                Icons.add_rounded,
                color: inkOn(palette.accent),
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _RailItem(
            key: const ValueKey('nav-account'),
            icon: Icons.cloud_sync_rounded,
            label: 'Account',
            selected: index == 2,
            onTap: () => onSelect(2),
          ),
          const SizedBox(height: 8),
          _RailItem(
            key: const ValueKey('nav-settings'),
            icon: Icons.tune_rounded,
            label: 'Settings',
            selected: index == 3,
            onTap: () => onSelect(3),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 60,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? palette.accent.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? palette.accent.withValues(alpha: 0.25)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? palette.accent : palette.textMuted,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? palette.textPrimary : palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
