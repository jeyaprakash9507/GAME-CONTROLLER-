/// A server discovered via UDP broadcast or QR scan.
class ServerInfo {
  final String ip;
  final int port;
  final String name;
  /// True if this server was discovered via QR scan (already verified)
  final bool fromQr;

  const ServerInfo({
    required this.ip,
    required this.port,
    required this.name,
    this.fromQr = false,
  });

  @override
  String toString() => '$name ($ip:$port)';
}
