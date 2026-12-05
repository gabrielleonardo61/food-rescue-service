
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'auth/auth_repository.dart';
import 'auth/auth_state.dart';
import 'auth/session_storage.dart';
import 'core/api_client.dart';
import 'core/config.dart';
import 'core/notifikasi.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = SecureSessionStorage();

  final apiClient = ApiClient(
    baseUrl: apiBaseUrl,
    readToken: () async {
      final session = await storage.read();
      return session?.token;
    },
  );

  final auth = AuthState(
    repository: ApiAuthRepository(apiClient),
    storage: storage,
  );

  apiClient.saatSesiHabis = auth.sesiHabis;
  auth.restore().then((_) => mulaiNotifikasi(apiClient, auth));
  runApp(
    FoodRescueApp(
      auth: auth,
      apiClient: apiClient,
    ),
  );
}
