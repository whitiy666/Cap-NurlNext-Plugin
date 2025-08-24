class ChallengeResponse {
  final String token;
  final Map<String, dynamic> challenge;
  final int expires;

  ChallengeResponse({
    required this.token,
    required this.challenge,
    required this.expires,
  });

  factory ChallengeResponse.fromJson(Map<String, dynamic> json) {
    return ChallengeResponse(
      token: json['token'],
      challenge: json['challenge'],
      expires: json['expires'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'challenge': challenge,
      'expires': expires,
    };
  }
}