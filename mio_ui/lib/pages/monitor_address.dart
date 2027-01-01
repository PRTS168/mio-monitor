/// A user-entered LAN endpoint. IPv6 needs brackets only when specifying a port.
({String host, int port}) parseMonitorAddress(String input) {
  final text = input.trim();
  if (text.isEmpty) throw const FormatException('请输入设备地址');
  if (RegExp(r'\s|[/\\?#@]').hasMatch(text)) {
    throw const FormatException('请输入主机名或 IP 地址，不要包含网址路径');
  }
  var host = text;
  String? portText;
  if (text.startsWith('[')) {
    final end = text.indexOf(']');
    if (end < 0) throw const FormatException('IPv6 地址缺少右方括号');
    host = text.substring(1, end);
    final suffix = text.substring(end + 1);
    if (suffix.isNotEmpty) {
      if (!suffix.startsWith(':')) {
        throw const FormatException('方括号后只能填写 :端口');
      }
      portText = suffix.substring(1);
    }
    if (!host.contains(':')) {
      throw const FormatException('方括号仅用于 IPv6 地址');
    }
  } else if (text.contains('[') || text.contains(']')) {
    throw const FormatException('请使用 [IPv6]:端口 格式');
  } else if (':'.allMatches(text).length == 1) {
    final colon = text.indexOf(':');
    host = text.substring(0, colon);
    portText = text.substring(colon + 1);
  }
  if (host.isEmpty) throw const FormatException('请输入设备主机名或 IP 地址');
  if (host.contains(':')) {
    final parts = host.split('%');
    if (parts.length > 2 ||
        (parts.length == 2 &&
            !RegExp(r'^[A-Za-z0-9_.~-]+$').hasMatch(parts[1]))) {
      throw const FormatException('IPv6 网络接口格式不正确');
    }
    try {
      Uri.parseIPv6Address(parts.first);
    } on FormatException {
      throw const FormatException('IPv6 地址格式不正确');
    }
  } else if (RegExp(r'^[0-9.]+$').hasMatch(host)) {
    final octets = host.split('.');
    if (octets.length != 4 ||
        octets.any(
          (part) => part.isEmpty || (int.tryParse(part) ?? 256) > 255,
        )) {
      throw const FormatException('IPv4 地址格式不正确');
    }
  } else {
    final name = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
    final labels = name.split('.');
    if (name.length > 253 ||
        labels.any(
          (label) =>
              label.isEmpty ||
              label.length > 63 ||
              !RegExp(
                r'^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$',
              ).hasMatch(label),
        )) {
      throw const FormatException('主机名格式不正确');
    }
  }
  final port = portText == null ? 45810 : int.tryParse(portText);
  if (port == null ||
      port < 1 ||
      port > 65535 ||
      (portText != null && !RegExp(r'^\d+$').hasMatch(portText))) {
    throw const FormatException('端口应为 1–65535 的整数');
  }
  return (host: host, port: port);
}
