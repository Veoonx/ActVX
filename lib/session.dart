class Session {
  final bool success;
  final String? message;
  final String? username;
  final String? firmaKodu;
  final String? firmaAdi;
  final String? localApiUrl;
  final String? localApiKey;

  Session({
    required this.success,
    this.message,
    this.username,
    this.firmaKodu,
    this.firmaAdi,
    this.localApiUrl,
    this.localApiKey,
  });

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      success: json["success"] == true,
      message: json["message"],
      username: json["username"],
      firmaKodu: json["firmaKodu"],
      firmaAdi: json["firmaAdi"],
      localApiUrl: json["localApiUrl"],
      localApiKey: json["localApiKey"],
    );
  }
}
