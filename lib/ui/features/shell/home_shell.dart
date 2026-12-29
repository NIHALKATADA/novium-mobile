import 'dart:async';

import 'package:flutter/services.dart';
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
  AppStore? _store;
  bool _scheduledInitialDriveSync = false;
  int _index = 0;
  final Set<int> _mountedTabs = {0};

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
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      unawaited(_store?.flushPendingSaves());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _goTo(int index) {
    if (index == _index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _mountedTabs.add(index);
      _index = index;
    });
  }

  Widget _buildTab(int index) {
    return switch (index) {
      0 => DashboardPage(onNavigate: _goTo),
      1 => const LibraryPage(),
      2 => const AccountPage(),
      _ => const SettingsPage(),
    };
  }

  Future<void> _openAdd() async {
    HapticFeedback.lightImpact();
    await showAddEditGameSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    // IndexedStack preserves scroll positions, Library filters, and search
    // queries across visited tabs, while lazy-mounting unvisited tabs and
    // disabling HeroMode on offstage tabs so offstage covers can never hijack
    // or stall shared-element transitions on the active tab.
    final tabBody = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < 4; i++)
          HeroMode(
            enabled: _index == i,
            child: _mountedTabs.contains(i)
                ? RepaintBoundary(child: _buildTab(i))
                : const SizedBox.shrink(),
          ),
      ],
    );

    final scaffold = wide
        ? Scaffold(
            backgroundColor: palette.bg,
            body: SafeArea(
              child: Row(
                children: [
                  _SideRail(index: _index, onSelect: _goTo, onAdd: _openAdd),
                  Expanded(child: tabBody),
                ],
              ),
            ),
          )
        : Scaffold(
            backgroundColor: palette.bg,
            body: tabBody,
            bottomNavigationBar: _BottomNav(
              index: _index,
              onSelect: _goTo,
              onAdd: _openAdd,
            ),
          );

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index != 0) {
          _goTo(0);
        }
      },
      child: scaffold,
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.bgAccent,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  key: const ValueKey('nav-home'),
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Home',
                  selected: index == 0,
                  onTap: () => onSelect(0),
                ),
              ),
              Expanded(
                child: _NavItem(
                  key: const ValueKey('nav-library'),
                  icon: Icons.grid_view_outlined,
                  activeIcon: Icons.grid_view_rounded,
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
                  icon: Icons.cloud_outlined,
                  activeIcon: Icons.cloud_done_rounded,
                  label: 'Account',
                  selected: index == 2,
                  onTap: () => onSelect(2),
                ),
              ),
              Expanded(
                child: _NavItem(
                  key: const ValueKey('nav-settings'),
                  icon: Icons.tune_outlined,
                  activeIcon: Icons.tune_rounded,
                  label: 'Settings',
                  selected: index == 3,
                  onTap: () => onSelect(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: selected ? 18 : 0,
              height: 2,
              margin: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(
                color: palette.accent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Icon(
              selected ? activeIcon : icon,
              size: 20,
              color: selected ? palette.accent : palette.textMuted,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? palette.textPrimary : palette.textMuted,
              ),
            ),
          ],
        ),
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
      child: Semantics(
        button: true,
        label: 'Add game',
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 40,
                height: 34,
                decoration: BoxDecoration(
                  color: palette.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.borderStrong),
                ),
                child: Icon(
                  Icons.add_rounded,
                  color: palette.textPrimary,
                  size: 20,
                ),
              ),
            ),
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
      width: 78,
      decoration: BoxDecoration(
        color: palette.bgAccent,
        border: Border(right: BorderSide(color: palette.border)),
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 16),
            const BrandMark(size: 32),
            const SizedBox(height: 24),
            _RailItem(
              key: const ValueKey('nav-home'),
              icon: Icons.home_rounded,
              label: 'Home',
              selected: index == 0,
              onTap: () => onSelect(0),
            ),
            const SizedBox(height: 6),
            _RailItem(
              key: const ValueKey('nav-library'),
              icon: Icons.grid_view_rounded,
              label: 'Library',
              selected: index == 1,
              onTap: () => onSelect(1),
            ),
            const SizedBox(height: 14),
            _AddNavButton(key: const ValueKey('nav-add'), onTap: onAdd),
            const SizedBox(height: 14),
            _RailItem(
              key: const ValueKey('nav-account'),
              icon: Icons.cloud_done_rounded,
              label: 'Account',
              selected: index == 2,
              onTap: () => onSelect(2),
            ),
            const SizedBox(height: 6),
            _RailItem(
              key: const ValueKey('nav-settings'),
              icon: Icons.tune_rounded,
              label: 'Settings',
              selected: index == 3,
              onTap: () => onSelect(3),
            ),
            const SizedBox(height: 16),
          ],
        ),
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
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 160),
          width: 58,
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? palette.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? palette.accent.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? palette.accent : palette.textMuted,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? palette.textPrimary : palette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
