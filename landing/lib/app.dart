import 'package:advanced_forms_landing/components/footer.dart';
import 'package:advanced_forms_landing/components/hero.dart';
import 'package:advanced_forms_landing/components/nav_bar.dart';
import 'package:advanced_forms_landing/components/sections.dart';
import 'package:advanced_forms_landing/examples.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// The landing page: what advanced_forms is, five live demos, where to go next.
class App extends StatelessComponent {
  const App({required this.version, super.key});

  final String version;

  @override
  Component build(BuildContext context) {
    return .fragment([
      const a(href: '#main', classes: 'af-skip-link', [
        .text('Skip to content'),
      ]),
      const NavBar(),
      .element(
        tag: 'main',
        id: 'main',
        classes: 'af-landing',
        children: [
          Hero(version: version, demo: loadExample('hero')),
          // Right under the fold: the fastest way to a working form comes
          // before the explanation of how forms work.
          const SkillBand(),
          ModelSection(example: loadExample('signup')),
          ValidationSection(example: loadExample('modes')),
          AsyncSection(example: loadExample('async')),
          DraftSection(example: loadExample('draft')),
          const Features(),
        ],
      ),
      SiteFooter(version: version),
    ]);
  }
}
