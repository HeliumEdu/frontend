import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Shows snack bars inside a compact dialog, over its content, rather than
/// behind its barrier on the page.
class DialogSnackBarScope extends StatelessWidget {
  final Widget child;

  const DialogSnackBarScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      child: Stack(
        children: [
          child,
          Positioned.fill(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: const _SnackBarHitsOnly(
                child: Scaffold(backgroundColor: Colors.transparent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SnackBarHitsOnly extends SingleChildRenderObjectWidget {
  const _SnackBarHitsOnly({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSnackBarHitsOnly();
}

class _RenderSnackBarHitsOnly extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final probe = BoxHitTestResult();
    super.hitTest(probe, position: position);
    final hitsSnackBar = probe.path.any((entry) => entry.target is RenderCustomMultiChildLayoutBox);
    return hitsSnackBar && super.hitTest(result, position: position);
  }
}
