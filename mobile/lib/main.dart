import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'auth/auth_repository.dart';
import 'auth/auth_state.dart';
import 'auth/session_storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthState(
    repository: FakeAuthRepository(),
    storage: SecureSessionStorage(),
  );
  auth.restore();
  runApp(FoodRescueApp(auth: auth));
}
