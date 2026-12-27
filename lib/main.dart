import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/authentication_gate.dart';
import 'services/backup_scheduler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  try {
    await BackupScheduler().initialize();
  } catch (_) {
    debugPrint('O agendamento não pôde ser inicializado.');
  }
  runApp(const GestaoHorariosApp());
}

class GestaoHorariosApp extends StatelessWidget {
  const GestaoHorariosApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gestão de Horários',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            primarySwatch: Colors.indigo,
            scaffoldBackgroundColor: Colors.grey.shade50,
            appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xFF1A237E),
                foregroundColor: Colors.white,
                elevation: 0)),
        home: const AuthenticationGate(),
      );
}
