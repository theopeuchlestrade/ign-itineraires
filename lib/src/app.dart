import 'package:material_ui/material_ui.dart';
import 'package:ign_itineraires/src/app_dependencies.dart';
import 'package:ign_itineraires/src/features/routing/presentation/routing_page.dart';
import 'package:ign_itineraires/src/theme/app_theme.dart';

class IgnItinerairesApp extends StatefulWidget {
  IgnItinerairesApp({super.key, AppDependencies? dependencies})
    : dependencies = dependencies ?? AppDependencies.production(),
      ownsDependencies = dependencies == null;

  final AppDependencies dependencies;
  final bool ownsDependencies;

  @override
  State<IgnItinerairesApp> createState() => _IgnItinerairesAppState();
}

class _IgnItinerairesAppState extends State<IgnItinerairesApp> {
  @override
  void dispose() {
    if (widget.ownsDependencies) widget.dependencies.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IGN Itinéraires',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      home: RoutingPage(dependencies: widget.dependencies),
    );
  }
}
