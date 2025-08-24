class RedeemResponse {
  final bool success;
  final String? token;
  final String? error;

  RedeemResponse({required this.success, this.token, this.error});

  factory RedeemResponse.fromJson(Map<String, dynamic> json) {
    return RedeemResponse(
      success: json['success'],
      token: json['token'],
      error: json['error'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'success': success,
      if (token != null) 'token': token,
      if (error != null) 'error': error,
    };
  }
}