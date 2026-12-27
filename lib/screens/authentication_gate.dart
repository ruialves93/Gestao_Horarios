import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../services/device_lock.dart';
import 'main_screen.dart';

class AuthenticationGate extends StatefulWidget {
  const AuthenticationGate({super.key});
  @override
  State<AuthenticationGate> createState() => _AuthenticationGateState();
}

class _AuthenticationGateState extends State<AuthenticationGate> {
  final _pin = TextEditingController();
  bool _busy = true;
  bool _biometric = false;
  bool _initialized = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _enter() {
    if (mounted) {
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const MainScreen()));
    }
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await AuthService.estado();
      if (!mounted) return;
      _initialized = true;
      _biometric = status.biometric;
      if (!status.enabled) {
        _enter();
        return;
      }
      if (status.biometric && await AuthService.autenticarComBiometria()) {
        _enter();
        return;
      }
    } catch (_) {
      _initialized = false;
      _error =
          'Não foi possível verificar a segurança. Os dados mantêm-se protegidos. Tente novamente.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await DeviceLock.instance.verify(_pin.text)) {
        _enter();
        return;
      }
      final status = await DeviceLock.instance.status();
      _error = status.lockedUntil?.isAfter(DateTime.now()) == true
          ? 'Demasiadas tentativas. Aguarde antes de tentar novamente.'
          : 'PIN incorreto.';
    } catch (_) {
      _error = 'Não foi possível validar o PIN. Tente novamente.';
    } finally {
      _pin.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF1A237E),
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    child: Padding(
                        padding: const EdgeInsets.all(28),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.lock, color: Colors.white, size: 64),
                          const SizedBox(height: 24),
                          const Text('Gestão de Horários',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 24)),
                          const SizedBox(height: 24),
                          if (_busy)
                            const CircularProgressIndicator()
                          else if (!_initialized)
                            FilledButton(
                                onPressed: _load,
                                child: const Text('Tentar novamente'))
                          else ...[
                            TextField(
                                controller: _pin,
                                obscureText: true,
                                maxLength: 12,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                enableSuggestions: false,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                    labelText: 'PIN',
                                    filled: true,
                                    fillColor: Colors.white)),
                            FilledButton(
                                onPressed: _verify,
                                child: const Text('Desbloquear com PIN')),
                            if (_biometric)
                              TextButton.icon(
                                  icon: const Icon(Icons.fingerprint),
                                  label: const Text('Usar biometria'),
                                  onPressed: () async {
                                    if (await AuthService
                                        .autenticarComBiometria()) {
                                      _enter();
                                    }
                                  }),
                          ],
                          if (_error != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(_error!,
                                    style: const TextStyle(
                                        color: Colors.amberAccent))),
                        ]))))),
      );
}

Future<bool> confirmDeviceLock(BuildContext context) async {
  final status = await AuthService.estado();
  if (!status.enabled) return true;
  if (status.biometric && await AuthService.autenticarComBiometria()) {
    return true;
  }
  if (!context.mounted) return false;
  final controller = TextEditingController();
  bool busy = false;
  String? error;
  try {
    return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => StatefulBuilder(
                builder: (ctx, update) => PopScope(
                    canPop: !busy,
                    child: AlertDialog(
                      title: const Text('Confirme o PIN atual'),
                      content:
                          Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            controller: controller,
                            obscureText: true,
                            maxLength: 12,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ]),
                        if (error != null)
                          Text(error!,
                              style: const TextStyle(color: Colors.red)),
                        if (busy) const CircularProgressIndicator(),
                      ]),
                      actions: [
                        TextButton(
                            onPressed:
                                busy ? null : () => Navigator.pop(ctx, false),
                            child: const Text('Cancelar')),
                        FilledButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    update(() {
                                      busy = true;
                                      error = null;
                                    });
                                    try {
                                      if (await DeviceLock.instance
                                          .verify(controller.text)) {
                                        if (ctx.mounted) {
                                          Navigator.pop(ctx, true);
                                        }
                                      } else {
                                        if (ctx.mounted) {
                                          update(() => error =
                                              'PIN incorreto ou temporariamente bloqueado.');
                                        }
                                      }
                                    } catch (_) {
                                      if (ctx.mounted) {
                                        update(() => error =
                                            'Não foi possível verificar o PIN.');
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        update(() => busy = false);
                                      }
                                    }
                                  },
                            child: const Text('Confirmar')),
                      ],
                    )))) ??
        false;
  } finally {
    controller.dispose();
  }
}
