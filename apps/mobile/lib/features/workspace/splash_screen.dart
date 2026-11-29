import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/iris_view.dart';

/// Shown while the stored session is restored. The iris is idle (breathing):
/// restoring is local + a refresh call, not an analysis.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Scaffold(
      backgroundColor: ava.palette.canvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Hero(
              tag: 'ava-iris-mark',
              child: IrisView(state: IrisState.idle, size: 96),
            ),
            const SizedBox(height: AvaSpace.s5),
            Text(context.l10n.splashLoading, style: ava.text.small),
          ],
        ),
      ),
    );
  }
}
