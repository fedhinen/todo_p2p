import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:bip39_mnemonic/bip39_mnemonic.dart';
import 'package:cryptography/cryptography.dart';
import 'package:uuid/uuid.dart';
import '../utils/preferences.dart';
import '../utils/secure_storage.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _currentStep = 0;
  String? _mnemonic;
  bool _mnemonicCopied = false;
  final TextEditingController _mnemonicController = TextEditingController();

  @override
  void dispose() {
    _mnemonicController.dispose();
    super.dispose();
  }

  Future<void> _generateMnemonic() async {
    try {
      final mnemonic = Mnemonic.generate(
        Language.english,
        length: MnemonicLength.words15,
      );
      setState(() {
        _mnemonic = mnemonic.sentence;
        _mnemonicCopied = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al generar la llave: $e')),
        );
      }
    }
  }

  Future<void> _copyToClipboard() async {
    if (_mnemonic != null) {
      await Clipboard.setData(ClipboardData(text: _mnemonic!));
      setState(() {
        _mnemonicCopied = true;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Llave copiada al portapapeles')),
        );
      }
    }
  }

  Future<void> _completeOnboarding() async {
    try {
      final mnemonicToUse = _mnemonic ?? _mnemonicController.text.trim();

      if (mnemonicToUse.isEmpty) {
        throw Exception('No hay llave mnemotécnica');
      }

      final mnemonic = Mnemonic.fromSentence(mnemonicToUse, Language.english);

      final algorithm = Ed25519();
      final sha256 = Sha256();

      final entropyHash = await sha256.hash(mnemonic.entropy);
      final groupSeed = Uint8List.fromList(entropyHash.bytes);
      final groupKeyPair = await algorithm.newKeyPairFromSeed(groupSeed);
      final groupPublicKey = await groupKeyPair.extractPublicKey();
      final groupId = groupPublicKey.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

      final deviceId = const Uuid().v4();
      final deviceSeedData = [...mnemonic.entropy, ...deviceId.codeUnits];
      final deviceEntropyHash = await sha256.hash(deviceSeedData);
      final deviceSeed = Uint8List.fromList(deviceEntropyHash.bytes);
      final deviceKeyPair = await algorithm.newKeyPairFromSeed(deviceSeed);

      final devicePublicKey = await deviceKeyPair.extractPublicKey();
      final devicePrivateKeyData = await deviceKeyPair.extractPrivateKeyBytes();

      final devicePublicKeyString = devicePublicKey.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final devicePrivateKeyString = devicePrivateKeyData
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

      final secureStorage = SecureStorage();
      await secureStorage.setGroupId(groupId);
      await secureStorage.setPublicKey(devicePublicKeyString);
      await secureStorage.setPrivateKey(devicePrivateKeyString);
      await secureStorage.setMnemonic(mnemonicToUse);

      final preferences = Preferences();
      await preferences.setDeviceId(deviceId);
      await preferences.setOnboardingCompleted(true);

      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al completar onboarding: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración Inicial')),
      body: Stepper(
        currentStep: _currentStep,
        onStepContinue: () {
          if (_currentStep == 0) {
            setState(() => _currentStep = 1);
          } else if (_currentStep == 1) {
            if (_mnemonic != null && _mnemonicCopied) {
              setState(() => _currentStep = 2);
            } else if (_mnemonicController.text.trim().isNotEmpty) {
              setState(() => _currentStep = 2);
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Debes generar y copiar la llave, o ingresar una llave existente',
                  ),
                ),
              );
            }
          } else if (_currentStep == 2) {
            _completeOnboarding();
          }
        },
        onStepCancel: () {
          if (_currentStep > 0) {
            setState(() => _currentStep -= 1);
          }
        },
        controlsBuilder: (context, details) {
          final isLastStep = _currentStep == 2;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                ElevatedButton(
                  onPressed: details.onStepContinue,
                  child: Text(isLastStep ? 'Finalizar' : 'Siguiente'),
                ),
                const SizedBox(width: 8),
                if (_currentStep > 0)
                  TextButton(
                    onPressed: details.onStepCancel,
                    child: const Text('Atrás'),
                  ),
              ],
            ),
          );
        },
        steps: [
          Step(
            title: const Text('Bienvenido'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.cloud_sync,
                        size: 80,
                        color: Theme.of(context).primaryColor,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Todo P2P',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Aplicación de tareas descentralizada',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
            isActive: _currentStep >= 0,
            state: _currentStep > 0 ? StepState.complete : StepState.indexed,
          ),

          Step(
            title: const Text('Configurar Llave'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Para usar esta aplicación necesitas una llave de seguridad.',
                  style: TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 20),

                ElevatedButton.icon(
                  onPressed: _generateMnemonic,
                  icon: const Icon(Icons.vpn_key),
                  label: const Text('Generar Nueva Llave'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),

                if (_mnemonic != null) ...[
                  const SizedBox(height: 20),
                  const Text(
                    '¡IMPORTANTE! Guarda esta llave en un lugar seguro:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SelectableText(
                      _mnemonic!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _copyToClipboard,
                    icon: Icon(_mnemonicCopied ? Icons.check : Icons.copy),
                    label: Text(
                      _mnemonicCopied ? 'Copiado' : 'Copiar al Portapapeles',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _mnemonicCopied ? Colors.green : null,
                    ),
                  ),
                ],

                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),

                const Text(
                  'O ingresa una llave existente:',
                  style: TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _mnemonicController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Llave mnemotécnica (15 palabras)',
                    hintText: 'palabra1 palabra2 palabra3...',
                  ),
                  maxLines: 3,
                  enabled: _mnemonic == null,
                ),
                const SizedBox(height: 8),
              ],
            ),
            isActive: _currentStep >= 1,
            state: _currentStep > 1 ? StepState.complete : StepState.indexed,
          ),

          Step(
            title: const Text('Finalizar'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 80,
                        color: Colors.green[600],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '¡Todo listo!',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Tu aplicación está configurada y lista para usar.',
                        style: TextStyle(fontSize: 16),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
            isActive: _currentStep >= 2,
            state: _currentStep > 2 ? StepState.complete : StepState.indexed,
          ),
        ],
      ),
    );
  }
}
