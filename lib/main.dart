import 'package:flutter/material.dart';
import 'store.dart';
import 'screens.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  await store.load();
  store.startAuto();
  runApp(App(store));
}

class App extends StatelessWidget {
  final Store store;
  const App(this.store, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => MaterialApp(
          title: 'Facturation Eau & Électricité',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: store.role.isEmpty
              ? LoginPage(store)
              : (store.role == 'abonne' ? AbonneShell(store) : StaffShell(store)),
        ),
      );
}
