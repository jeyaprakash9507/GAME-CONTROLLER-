import re

path = 'C:/New folder/client_v4/lib/state/controller_state.dart'

with open(path, 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Remove _PhoneCtrlCipher class and its imports if needed
content = re.sub(r'class _PhoneCtrlCipher \{.*?\n\}\n', '', content, flags=re.DOTALL)
content = re.sub(r'import \'package:crypto/crypto.dart\';\n', '', content)
content = re.sub(r"import 'dart:io';\n", "import 'dart:io';\nimport 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';\n", content)

# 2. Replace network state variables
content = re.sub(r'RawDatagramSocket\?.*?_socket;', 'BluetoothConnection? _connection;', content)
content = re.sub(r'InternetAddress\?.*?_serverAddr;', '', content)
content = re.sub(r'List<int>\?.*?_sessionToken;', '', content)
content = re.sub(r'Uint8List\?.*?_qrToken;', '', content)
content = re.sub(r'_PhoneCtrlCipher\?.*?_cipher;', '', content)
content = re.sub(r'void setQrToken\(Uint8List token\) \{.*?\}', '', content, flags=re.DOTALL)

# 3. Replace connect and connection logic
new_connect_logic = """
  Future<void> connectAuto() async {
    if (_status == ConnectionStatus.connecting) return;
    _status = ConnectionStatus.connecting;
    notifyListeners();
    try {
      List<BluetoothDevice> devices = await FlutterBluetoothSerial.instance.getBondedDevices();
      for (var device in devices) {
        try {
          _connection = await BluetoothConnection.toAddress(device.address);
          _status = ConnectionStatus.connected;
          _listenToConnection();
          WakelockPlus.enable();
          _sendTimer = Timer.periodic(const Duration(milliseconds: 16), (_) => _send());
          notifyListeners();
          return;
        } catch (e) {
          continue;
        }
      }
    } catch(e) {
      print(e);
    }
    _status = ConnectionStatus.disconnected;
    notifyListeners();
  }

  void _listenToConnection() {
    _connection!.input!.listen((Uint8List data) {
      _onBluetoothDataReceived(data);
    }).onDone(() {
      disconnect();
    });
  }

  // A small buffer for incoming stream
  List<int> _incomingBuffer = [];
  void _onBluetoothDataReceived(Uint8List data) {
    // We don't strictly need to parse inbound packets if server doesn't send much
    // but we can parse STATS, RUMBLE, FILE_ACK here.
    // For simplicity, just append and consume if needed.
  }
"""

# Replace `Future<void> connect(String host, int port) async { ... }` up to `Future<void> _saveLastConnection() async {`
content = re.sub(r'Future<void> connect\(String host, int port\).*?void disconnect\(\) \{', new_connect_logic + '\n  void disconnect() {', content, flags=re.DOTALL)

content = re.sub(r'_socket\?\.close\(\);\s*_socket = null;', '_connection?.close(); _connection = null;', content)

# 4. Fix _send loops
content = re.sub(r'void _send\(\) \{.*?if \(_socket == null.*?\}', 
                 'void _send() {\n    if (_connection == null || !_connection!.isConnected) return;\n    if (_mode == InputMode.gamepad) _sendGamepadPacket();\n  }', 
                 content, flags=re.DOTALL)

content = re.sub(r'Uint8List _wrapPayload\(Uint8List typeAndPayload\) \{.*?\}', '', content, flags=re.DOTALL)

new_raw_send = """
  void _rawSend(Uint8List packet) {
    if (_connection != null && _connection!.isConnected) {
      final len = packet.length;
      final header = Uint8List.fromList([(len >> 8) & 0xFF, len & 0xFF]);
      _connection!.output.add(header);
      _connection!.output.add(packet);
    }
  }
"""
content = re.sub(r'void _rawSend\(Uint8List packet\) \{.*?\}', new_raw_send, content, flags=re.DOTALL)

content = content.replace('_rawSend(_wrapPayload(bd.buffer.asUint8List()));', '_rawSend(bd.buffer.asUint8List());')

with open(path, 'w', encoding='utf-8') as f:
    f.write(content)
