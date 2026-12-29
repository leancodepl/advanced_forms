/*
 * AI-Provenance:
 *   model: Claude Fable 5.2
 *   harness: Claude Code
 */
import 'package:flutter/material.dart';

/// A phone with one app on it, for an example about what survives when the
/// system kills that app.
///
/// While [app] is given it runs on the screen. When it becomes null the app
/// is killed where the reader can see it: it shrinks to a card and is flung
/// off the top, as in an app switcher, and its widgets (and so its form) are
/// disposed. What is left is the home screen with the app's icon; tapping it
/// calls [onOpen]. An [app] given again is a new launch, with new state.
///
/// [beside] is what lives outside the app, such as the storage and the button
/// that kills it. It sits next to the phone, or under it on a narrow island.
class DocsPhone extends StatefulWidget {
  const DocsPhone({
    super.key,
    required this.appName,
    required this.app,
    required this.onOpen,
    this.beside = const [],
  });

  final String appName;

  /// The running app, or null while it is killed.
  final Widget? app;

  /// Called when the reader taps the app's icon on the home screen.
  final VoidCallback onOpen;

  final List<Widget> beside;

  @override
  State<DocsPhone> createState() => _DocsPhoneState();
}

class _DocsPhoneState extends State<DocsPhone> {
  // A new key per launch, so an app opened again never gets the state of the
  // one that is still flying off the screen.
  var _launch = 0;

  @override
  void didUpdateWidget(DocsPhone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app == null && widget.app != null) {
      _launch++;
    }
  }

  Widget _transition(Widget child, Animation<double> animation) {
    if (child.key == _HomeScreen.switcherKey) {
      return FadeTransition(opacity: animation, child: child);
    }
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        if (animation.status == AnimationStatus.reverse) {
          // Killed: the app shrinks to a card, then is flung off the top.
          final gone = 1 - t;
          final shrink = Curves.easeOut.transform((gone / 0.4).clamp(0, 1));
          final fling = Curves.easeInCubic.transform(
            ((gone - 0.3) / 0.7).clamp(0, 1),
          );
          return IgnorePointer(
            child: FractionalTranslation(
              translation: Offset(0, -1.15 * fling),
              child: Transform.scale(
                scale: 1 - 0.22 * shrink,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22 * shrink),
                  child: child,
                ),
              ),
            ),
          );
        }
        // Opened: the app grows out of its icon.
        return Opacity(
          opacity: Curves.easeOut.transform(t),
          child: Transform.scale(
            scale: 0.3 + 0.7 * Curves.easeOutCubic.transform(t),
            alignment: const Alignment(-0.7, -0.75),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final app = widget.app;

    final phone = _Frame(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        reverseDuration: const Duration(milliseconds: 650),
        transitionBuilder: _transition,
        // The app is drawn over the home screen, whichever of the two is on
        // its way out.
        layoutBuilder: (currentChild, previousChildren) => Stack(
          fit: StackFit.expand,
          children: app == null
              ? [?currentChild, ...previousChildren]
              : [...previousChildren, ?currentChild],
        ),
        child: app == null
            ? _HomeScreen(
                key: _HomeScreen.switcherKey,
                appName: widget.appName,
                onOpen: widget.onOpen,
              )
            : Material(
                key: ValueKey(_launch),
                color: scheme.surface,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: app,
                ),
              ),
      ),
    );

    if (widget.beside.isEmpty) {
      return Center(child: phone);
    }
    final beside = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widget.beside,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 400) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: phone),
              beside,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            phone,
            const SizedBox(width: 14),
            Expanded(child: beside),
          ],
        );
      },
    );
  }
}

/// The body of the phone: a dark bezel around a screen with a status bar.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w700,
    );

    return Container(
      width: 240,
      height: 470,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0B0D),
        borderRadius: BorderRadius.circular(38),
        border: Border.all(color: scheme.outline, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(29),
        child: Material(
          color: scheme.surface,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 14, 4),
                child: Row(
                  children: [
                    Text('9:41', style: small),
                    const Spacer(),
                    Container(
                      width: 56,
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B0B0D),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    const Spacer(),
                    Icon(Icons.wifi, size: 13, color: scheme.onSurface),
                    const SizedBox(width: 3),
                    Icon(Icons.battery_full, size: 13, color: scheme.onSurface),
                  ],
                ),
              ),
              Expanded(child: ClipRect(child: child)),
              Container(
                width: 96,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What is on the screen while the app is killed: its icon, and nothing else.
class _HomeScreen extends StatelessWidget {
  const _HomeScreen({super.key, required this.appName, required this.onOpen});

  static const switcherKey = ValueKey('home');

  final String appName;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.primary.withValues(alpha: 0.22), scheme.surface],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                label: 'Open $appName',
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.assignment_outlined,
                          color: scheme.onPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(appName, style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            Text(
              'The app was killed.\nNothing of it is left in memory.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tap its icon to open it again.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
