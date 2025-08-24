import 'dart:async';
import 'dart:isolate';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cap_nurlnext_plugin/api/models/redeem_response.dart';
import 'package:crypto/crypto.dart' as crypto;

import '../api_client.dart';
import '../models/redeem_request.dart';


enum CaptchaState { initial, loading, verifying, success, error }

// --- PoW Helper Functions ---

// Replicates the `a(t, e)` function from JS
// This is the custom hash function used to generate targets
String customHash(String input, int length) {
  // Replicates the FNV-1a hash function used in JS
  int hash = 2166136261; // FNV offset basis for 32-bit
  for (int i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    // Simulate JS bitwise operations (implicit 32-bit in JS)
    hash = (hash + (hash << 1) + (hash << 4) + (hash << 7) + (hash << 8) + (hash << 24)) & 0xFFFFFFFF;
  }
  // Ensure unsigned 32-bit result (>>> 0 in JS)
  hash = hash & 0xFFFFFFFF;

  // Replicates the r() function and hex string generation
  String result = "";
  while (result.length < length) {
    // hash = hash ^ (hash << 13)
    hash ^= (hash << 13) & 0xFFFFFFFF;
    // hash = hash ^ (hash >>> 17)
    hash ^= (hash >> 17) & 0xFFFFFFFF; // >>> is >> for unsigned in Dart when masked
    // hash = hash ^ (hash << 5)
    hash ^= (hash << 5) & 0xFFFFFFFF;
    // Get 32-bit unsigned result
    int value = hash & 0xFFFFFFFF;

    // Convert to hex and pad
    result += value.toRadixString(16).padLeft(8, '0');
  }
  return result.substring(0, length);
}

// Data structure to pass to the Isolate
class PowTask {
  final String salt;
  final String targetHex; // Hex string representing the target

  PowTask(this.salt, this.targetHex);
}

// Data structure for Isolate result
class PowResult {
  final int? nonce;
  final bool found;
  final String? error;
  final int isolateIndex; // To track which task this is for

  PowResult({this.nonce, required this.found, this.error, required this.isolateIndex});
}

// The actual PoW computation logic that will run in an Isolate
Future<void> _powIsolateEntryPoint(IsolateData isolateData) async {
  final SendPort sendPort = isolateData.sendPort;
  final PowTask task = isolateData.task;

  try {
    // Parse the target from hex string to Uint8List
    final Uint8List targetBytes = Uint8List(task.targetHex.length ~/ 2);
    for (int i = 0; i < targetBytes.length; i++) {
      final String byteString = task.targetHex.substring(i * 2, i * 2 + 2);
      targetBytes[i] = int.parse(byteString, radix: 16);
    }
    final int targetLength = targetBytes.length;

    int counter = 0;
    // Loop indefinitely until a solution is found or cancelled (handled by timeout/structure)
    while (true) {
      // Perform a batch of checks to reduce SendPort communication overhead
      for (int i = 0; i < 10000; i++) { // Batch size, similar to JS 5e4
        final int nonceToTest = counter + i;
        final String dataToHash = '${task.salt}$nonceToTest';
        final Uint8List dataBytes = utf8.encode(dataToHash);

        // Compute SHA-256 hash
        final List<int> hashBytes = crypto.sha256.convert(dataBytes).bytes;

        // Compare the first `targetLength` bytes of the hash with the target
        bool match = true;
        for (int j = 0; j < targetLength; j++) {
          if (hashBytes[j] != targetBytes[j]) {
            match = false;
            break;
          }
        }

        if (match) {
          // Solution found, send result back and exit isolate
          sendPort.send(PowResult(nonce: nonceToTest, found: true, isolateIndex: isolateData.index));
          return; // Exit the isolate function
        }
      }
      counter += 10000;
      // Optional: Send progress update or heartbeat if needed
      // For simplicity, we rely on the main thread's progress based on tasks completed.
    }
  } catch (e) {
    // Send error back
    sendPort.send(PowResult(found: false, error: e.toString(), isolateIndex: isolateData.index));
  }
}

// Helper class to pass data to the isolate along with its index
class IsolateData {
  final SendPort sendPort;
  final PowTask task;
  final int index;

  IsolateData(this.sendPort, this.task, this.index);
}



class CaptchaController {
  final ApiClient apiClient;
  final int workerCount;
  String? _verificationToken;
  int? _expiresTimestamp;
  String? get verificationToken => _verificationToken;
  CaptchaState _state = CaptchaState.initial;
  CaptchaState get state => _state;
  int? get expires => _expiresTimestamp;
  bool get isExpired {
    if (_expiresTimestamp == null) return false;
    return DateTime.now().millisecondsSinceEpoch > _expiresTimestamp!;
  }

  final StreamController<CaptchaState> _stateController = StreamController.broadcast();
  Stream<CaptchaState> get stateStream => _stateController.stream;

  final StreamController<double> _progressController = StreamController.broadcast();
  Stream<double> get progressStream => _progressController.stream;

  final StreamController<String> _errorController = StreamController.broadcast();
  Stream<String> get errorStream => _errorController.stream;

  final StreamController<RedeemResponse> _successController = StreamController.broadcast();
  Stream<RedeemResponse> get successStream => _successController.stream;

  final StreamController<String> _expiredController = StreamController.broadcast();
  Stream<String> get expiredStream => _expiredController.stream;

  CaptchaController({required this.apiClient, this.workerCount = 4});

  Future<void> solve() async {
    if (_state == CaptchaState.loading || _state == CaptchaState.verifying) {
      return;
    }

    _setState(CaptchaState.loading);
    _progressController.add(0.0);

    try {
      final challengeResponse = await apiClient.generateChallenge();
      _setState(CaptchaState.verifying);
      _expiresTimestamp = challengeResponse.expires;
      _startExpirationCheck();


      List<List<String>> challengeList;
      if (challengeResponse.challenge is List) {
        challengeList = List<List<String>>.from(
            (challengeResponse.challenge as List).map((item) => List<String>.from(item)));
      } else {
        // {"c": 50, "s": 32, "d": 4}
        final Map<String, dynamic> challengeMap = challengeResponse.challenge;
        final int c = challengeMap['c'];
        final int s = challengeMap['s'];
        final int d = challengeMap['d'];
        final String tokenPrefix = challengeResponse.token;

        challengeList = [];
        for (int i = 1; i <= c; i++) {
          final String saltPart = '$tokenPrefix$i';
          final String targetPart = '$tokenPrefix${i}d'; // 'd' is appended as per JS
          final String saltHash = customHash(saltPart, s);
          final String targetHash = customHash(targetPart, d);
          challengeList.add([saltHash, targetHash]);
        }
      }


      final solutions = await _solveChallenges(challengeList);


      final redeemRequest = RedeemRequest(token: challengeResponse.token, solutions: solutions);
      final redeemResponse = await apiClient.verifySolution(redeemRequest);

      if (redeemResponse.success && redeemResponse.token != null) {
       // _verificationToken = redeemResponse.token;
        _setState(CaptchaState.success);
        _successController.add(redeemResponse);
      } else {
        final errorMessage = redeemResponse.error ?? 'Verification failed.';
        _setState(CaptchaState.error);
        _errorController.add(errorMessage);
      }
    } catch (e) {
      _setState(CaptchaState.error);
      _errorController.add(e.toString());
    }
  }

  // Replicates the `solveChallenges(e)` method logic using Isolates
  Future<List<int>> _solveChallenges(List<List<String>> challenges) async {
    final int totalChallenges = challenges.length;
    int solvedCount = 0;
    final List<int> solutions = List.filled(totalChallenges, 0); // Pre-allocate
    final Completer<void> allDone = Completer();

    // Create a ReceivePort to get results from Isolates
    final ReceivePort receivePort = ReceivePort();
    final StreamSubscription<dynamic> subscription = receivePort.listen((data) {
      if (data is PowResult) {
        solvedCount++;
        final progress = (solvedCount / totalChallenges) * 100;
        _progressController.add(progress);

        if (data.found && data.nonce != null) {
          solutions[data.isolateIndex] = data.nonce!;
        } else if (!data.found && data.error != null) {
          // Log error from isolate, but don't necessarily stop others
          print("Isolate ${data.isolateIndex} error: ${data.error}");
        }

        if (solvedCount == totalChallenges) {
          allDone.complete();
        }
      }
    });

    // Spawn Isolates for each challenge
    final List<Isolate> spawnedIsolates = [];
    for (int i = 0; i < challenges.length; i++) {
      final List<String> challengePair = challenges[i];
      final String saltHash = challengePair[0];
      final String targetHash = challengePair[1];

      final PowTask task = PowTask(saltHash, targetHash);
      final IsolateData isolateData = IsolateData(receivePort.sendPort, task, i);

      try {
        final Isolate isolate = await Isolate.spawn(_powIsolateEntryPoint, isolateData);
        spawnedIsolates.add(isolate);
      } catch (e) {
        // Handle isolate spawn failure
        solvedCount++;
        if (solvedCount == totalChallenges) {
          allDone.complete();
        }
        print("Failed to spawn isolate for task $i: $e");
      }
    }

    // Wait for all isolates to complete or timeout
    // A more robust implementation would include a timeout mechanism
    await allDone.future.timeout(Duration(minutes: 2), onTimeout: () {
      // Kill isolates on timeout
      for (var isolate in spawnedIsolates) {
        isolate.kill(priority: Isolate.immediate);
      }
      throw Exception("PoW computation timed out.");
    });

    // Clean up
    subscription.cancel();
    receivePort.close();

    // Kill any remaining isolates (shouldn't be any if completed normally)
    for (var isolate in spawnedIsolates) {
      isolate.kill(priority: Isolate.immediate);
    }

    return solutions;
  }

  Timer? _expirationTimer;

  void _startExpirationCheck() {
    if (_expiresTimestamp == null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final delay = Duration(milliseconds: (_expiresTimestamp! - now).clamp(1000, 3600000)); // 最大1小时

    _expirationTimer?.cancel();
    _expirationTimer = Timer(delay, () {
      if (isExpired && _verificationToken != null) {
        final expiredToken = _verificationToken!;
        _handleExpiration(expiredToken);
      }
    });
  }

  void _handleExpiration(String expiredToken) {
    reset(); // 会重置状态和 token
    _expiredController.add(expiredToken); // 通过 stream 通知
  }


  void reset() {
    _verificationToken = null;
    _setState(CaptchaState.initial);
    // Note: Cancelling ongoing isolates is complex and not fully handled here.
    // A production version might need a more sophisticated task management system.
  }

  void _setState(CaptchaState newState) {
    _state = newState;
    _stateController.add(_state);
  }

  void dispose() {
    _stateController.close();
    _progressController.close();
    _errorController.close();
    _successController.close();
    _expiredController.close();
    _expirationTimer?.cancel();
  }
}