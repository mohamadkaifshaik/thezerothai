import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../router/app_router.dart';
import 'app_state_view.dart';

/// What the router shows for a URL that matches no route (a mistyped link, an
/// old link to a page that moved). It replaces go_router's default error page,
/// which printed the raw `GoException` text to the person.
///
/// The person's way out is Home; the router sends a signed-out visitor from
/// there to the welcome page.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  static const title = "This page doesn't exist";
  static const body =
      'The link may be broken, or the page may have been removed.';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppPageBar(title: 'Page not found', showBack: false),
    body: SafeArea(
      child: AppStateView(
        icon: Icons.link_off_outlined,
        title: title,
        body: body,
        action: AppPillButton(
          label: 'Go to Home',
          compact: true,
          onPressed: () => context.go(AppRouter.homePath),
        ),
      ),
    ),
  );
}
