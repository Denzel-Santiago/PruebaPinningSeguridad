import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/counter_provider.dart';

// Constante para colocar el fingerprint SHA-256 real (sin dos puntos y en minúsculas)
const String expectedFingerprint = '6f73ed499d45eef00373fd96a420b119563265c1af9ac0556530898095c77071';

class CounterScreen extends ConsumerStatefulWidget {
  const CounterScreen({super.key});

  @override
  ConsumerState<CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends ConsumerState<CounterScreen> {
  bool _isPinningEnabled = false;
  bool _isLoading = false;
  String _result = '';

  Future<void> _testConnection() async {
    final requestId = DateTime.now().millisecondsSinceEpoch.toString();
    final mode = _isPinningEnabled ? 'on' : 'off';

    setState(() {
      _isLoading = true;
      _result = '';
    });

    debugPrint('[SSL_TEST] Pinning activado: $_isPinningEnabled');
    debugPrint('[SSL_TEST] Request ID: $requestId');

    // Configuración de confianza personalizada para debug si no hay pinning
    SecurityContext? debugContext;
    if (!_isPinningEnabled && kDebugMode) {
      try {
        final data = await rootBundle.load('assets/certs/http_toolkit_ca.pem');
        debugContext = SecurityContext(withTrustedRoots: true);
        debugContext.setTrustedCertificatesBytes(data.buffer.asUint8List());
        debugPrint('[SSL_TEST] CA de HTTP Toolkit cargada para depuración.');
      } catch (e) {
        debugPrint('[SSL_TEST] No se encontró assets/certs/http_toolkit_ca.pem. Usando configuración del sistema.');
      }
    }

    // Configuración básica de Dio con headers y query params de seguimiento
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {'X-SSL-Pinning-Mode': mode},
      queryParameters: {
        'requestId': requestId,
        'pinning': mode,
      },
    ));

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = debugContext != null ? HttpClient(context: debugContext) : HttpClient();
        
        if (_isPinningEnabled) {
          // El callback badCertificate solo permite que el flujo llegue a validateCertificate.
          // La validación real se delega estrictamente a la comparación de fingerprints.
          client.badCertificateCallback = (cert, host, port) => true;
        }
        return client;
      },
      validateCertificate: _isPinningEnabled
          ? (certificate, host, port) {
              if (certificate == null) {
                debugPrint('[SSL_TEST] Certificado aceptado: false (nulo)');
                return false;
              }

              // Validar el host exacto
              if (host != 'jsonplaceholder.typicode.com') {
                return false;
              }

              // Calcular SHA-256 sobre los bytes DER del certificado recibido
              final actualFingerprint = sha256
                  .convert(certificate.der)
                  .toString()
                  .toLowerCase()
                  .replaceAll(':', '')
                  .replaceAll(' ', '');
              
              final expected = expectedFingerprint.toLowerCase().replaceAll(':', '').replaceAll(' ', '');

              debugPrint('[SSL_TEST] Fingerprint esperado: $expected');
              debugPrint('[SSL_TEST] Fingerprint recibido: $actualFingerprint');

              final isAccepted = actualFingerprint == expected;
              debugPrint('[SSL_TEST] Certificado aceptado: $isAccepted');

              return isAccepted;
            }
          : null, // Sin pinning delegamos en la validación normal (o el debugContext)
    );

    try {
      final response = await dio.get('https://jsonplaceholder.typicode.com/todos/1');
      if (mounted) {
        setState(() {
          _result = 'Conexión exitosa\n'
              'Código HTTP: ${response.statusCode}\n'
              'Modo: ${_isPinningEnabled ? 'Con SSL Pinning' : 'Sin SSL Pinning'}\n'
              'Dato: ${response.data['title']}';
        });
      }
    } on DioException catch (e) {
      String errorMessage = 'Error de conexión';

      // Capturar errores de certificado o handshake TLS
      if (e.type == DioExceptionType.badCertificate ||
          e.error.toString().contains('handshake') ||
          e.error.toString().contains('CERTIFICATE_VERIFY_FAILED')) {
        errorMessage = 'Conexión bloqueada\n'
            'El certificado presentado por el servidor no coincide con el certificado autorizado.';
      } else if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        errorMessage = 'Error: Tiempo de espera agotado';
      } else {
        errorMessage = 'Error: ${e.message}';
      }

      if (mounted) {
        setState(() {
          _result = errorMessage;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _result = 'Error inesperado: $e';
        });
      }
    } finally {
      dio.close();
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final counter = ref.watch(counterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riverpod Counter & SSL Pinning'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              const Text(
                'Valor del contador:',
                style: TextStyle(fontSize: 20),
              ),
              Text(
                '${counter.value}',
                style: const TextStyle(
                  fontSize: 60,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(height: 40),
              const Text(
                'Práctica SSL Pinning',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                title: const Text('Activar SSL Pinning'),
                subtitle: const Text('Valida el certificado contra el fingerprint esperado'),
                value: _isPinningEnabled,
                onChanged: (value) {
                  setState(() {
                    _isPinningEnabled = value;
                    _result = '';
                  });
                },
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _testConnection,
                icon: const Icon(Icons.network_check),
                label: const Text('Probar conexión'),
              ),
              const SizedBox(height: 20),
              if (_isLoading)
                const CircularProgressIndicator()
              else if (_result.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _result.contains('exitosa') ? Colors.green.shade50 : Colors.red.shade50,
                    border: Border.all(
                      color: _result.contains('exitosa') ? Colors.green : Colors.red,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _result,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: _result.contains('exitosa') ? Colors.green.shade900 : Colors.red.shade900,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => ref.read(counterProvider.notifier).increment(),
        tooltip: 'Incrementar',
        child: const Icon(Icons.add),
      ),
    );
  }
}
