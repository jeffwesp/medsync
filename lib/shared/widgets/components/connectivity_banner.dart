import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/sync/sync_provider.dart';

/// An animated banner that shows the current connectivity state.
///
/// • **Offline**: a persistent amber bar slides in from the top.
/// • **Online**: a brief green confirmation bar appears and auto-dismisses
///   after [_onlineDismissDelay].
class ConnectivityBanner extends ConsumerStatefulWidget {
  const ConnectivityBanner({super.key});

  @override
  ConsumerState<ConnectivityBanner> createState() =>
      _ConnectivityBannerState();
}

class _ConnectivityBannerState extends ConsumerState<ConnectivityBanner>
    with SingleTickerProviderStateMixin {
  static const _onlineDismissDelay = Duration(seconds: 3);

  late final AnimationController _controller;

  bool? _previousOnline; // null = first build, no banner yet
  Timer? _dismissTimer;
  bool _showOfflineBanner = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _handleConnectivityChange(bool isOnline) {
    if (_previousOnline == isOnline) return;

    final wasOffline = _previousOnline == false;
    _previousOnline = isOnline;
    _dismissTimer?.cancel();

    if (!isOnline) {
      // Going offline → show persistent amber bar.
      setState(() => _showOfflineBanner = true);
      _controller.forward();
    } else if (wasOffline) {
      // Coming back online → swap to green, auto-dismiss after delay.
      setState(() => _showOfflineBanner = false);
      _controller.forward();
      _dismissTimer = Timer(_onlineDismissDelay, () {
        if (mounted) _controller.reverse();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectAsync = ref.watch(connectivityStreamProvider);
    connectAsync.whenData((isOnline) => _handleConnectivityChange(isOnline));

    // Nothing to show on first build (assumed online).
    if (_previousOnline == null) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (_controller.value == 0.0) return const SizedBox.shrink();
        return FadeTransition(
          opacity: _controller,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -1),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
      child: _showOfflineBanner
          ? _OfflineBanner()
          : _OnlineBanner(),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFFFF3CD),
        border: Border(
          bottom: BorderSide(color: Color(0xFFFFCA28), width: 1.5),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFFE65100),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'No internet connection — data is saved locally',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF7A4100),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(
            Icons.cloud_off_rounded,
            size: 16,
            color: Color(0xFFE65100),
          ),
        ],
      ),
    );
  }
}

class _OnlineBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFE8F5E9),
        border: Border(
          bottom: BorderSide(color: Color(0xFF66BB6A), width: 1.5),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFF2E7D32),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Back online — syncing your data…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF1B5E20),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor:
                  AlwaysStoppedAnimation<Color>(Color(0xFF2E7D32)),
            ),
          ),
        ],
      ),
    );
  }
}
