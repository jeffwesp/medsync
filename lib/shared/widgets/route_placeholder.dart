import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class RoutePlaceholder extends StatelessWidget {
  const RoutePlaceholder({
    super.key,
    required this.routeName,
    this.child,
    this.showBackToDebug = true,
  });

  final String routeName;
  final Widget? child;
  final bool showBackToDebug;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(routeName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                routeName,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              if (child != null) ...[
                const SizedBox(height: 32),
                child!,
              ],
              if (showBackToDebug) ...[
                const SizedBox(height: 32),
                OutlinedButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Back to debug'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
