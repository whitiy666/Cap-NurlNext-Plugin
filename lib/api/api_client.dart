import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models/challenge_response.dart';
import 'models/redeem_request.dart';
import 'models/redeem_response.dart';
import 'models/validate_request.dart';

class ApiClient {
  final String baseUrl;
  final http.Client? customClient;

  ApiClient({required this.baseUrl, this.customClient});

  http.Client get _client => customClient ?? http.Client();

  Future<ChallengeResponse> generateChallenge() async {
    final url = Uri.parse('$baseUrl/api/challenge');
    try {
      final response = await _client.post(
        url,
        headers: {'Content-Type': 'application/json'},
      );

      //print("响应内容: ${response.body}");

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        return ChallengeResponse.fromJson(jsonResponse);
      } else {
        // Handle HTTP errors
        throw Exception('Failed to generate challenge: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      throw Exception('Network error while generating challenge: $e');
    }
  }

  Future<RedeemResponse> verifySolution(RedeemRequest request) async {
    final url = Uri.parse('$baseUrl/api/redeem');
    try {
      var data = jsonEncode(request.toJson());
      final response = await _client.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: data,
      );

      //print("verifySolution请求 $data ; 响应内容: ${response.body}");

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);

        return RedeemResponse.fromJson(jsonResponse);
      } else {
        throw Exception('Failed to verify solution: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      throw Exception('Network error while verifying solution: $e');
    }
  }

  Future<bool> validateToken(ValidateRequest request) async {
    final url = Uri.parse('$baseUrl/api/validate');
    try {
      final response = await _client.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(request.toJson()),
      );

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        return jsonResponse['success'] == true;
      } else {
        throw Exception('Failed to validate token: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      throw Exception('Network error while validating token: $e');
    }
  }
}