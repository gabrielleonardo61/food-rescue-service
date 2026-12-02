import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth/auth_state.dart';
import 'router.dart';

class FoodRescueApp extends StatefulWidget {
  const FoodRescueApp({super.key, required this.auth});

  final AuthState auth;

  @override
  State<FoodRescueApp> createState() => _FoodRescueAppState();
}

class _FoodRescueAppState extends State<FoodRescueApp> {
  late final GoRouter _router = createRouter(widget.auth);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AuthState>.value(
      value: widget.auth,
      child: MaterialApp.router(
        title: 'FoodRescue',
        theme: ThemeData(colorSchemeSeed: const Color(0xFF18845F)),
        routerConfig: _router,
      ),
    );
  }
}
