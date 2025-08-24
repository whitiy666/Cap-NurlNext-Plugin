class ValidateRequest {
  final String token;
  final bool? keepToken;

  ValidateRequest({required this.token, this.keepToken});

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      if (keepToken != null) 'keepToken': keepToken,
    };
  }
}