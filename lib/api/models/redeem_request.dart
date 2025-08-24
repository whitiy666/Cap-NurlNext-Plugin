class RedeemRequest {
  final String token;
  final List<int> solutions;

  RedeemRequest({required this.token, required this.solutions});

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'solutions': solutions,
    };
  }
}