/// Supported QR payload formats and the draft that builds their payloads.
enum QrFormat {
  text('Text'),
  url('Link'),
  wifi('Wi-Fi'),
  email('Email'),
  sms('SMS'),
  phone('Phone'),
  geo('Location'),
  vcard('Contact');

  const QrFormat(this.label);
  final String label;
}

/// Editable fields shared by every format; only the relevant ones are used.
class QrDraft {
  String text = '';
  String url = '';
  String ssid = '';
  String password = '';
  bool wifiHidden = false;
  String email = '';
  String subject = '';
  String phoneNumber = '';
  String smsBody = '';
  String latitude = '';
  String longitude = '';
  String contactName = '';
  String company = '';

  /// The string that will be encoded in the QR image.
  String payloadFor(QrFormat format) {
    switch (format) {
      case QrFormat.text:
        return text.trim();
      case QrFormat.url:
        final value = url.trim();
        if (value.isEmpty) return '';
        return value.contains('://') ? value : 'https://$value';
      case QrFormat.wifi:
        if (ssid.trim().isEmpty) return '';
        final security = password.isEmpty ? 'nopass' : 'WPA';
        final hidden = wifiHidden ? ';H:true' : '';
        return 'WIFI:T:$security;S:${_escapeWifi(ssid)};P:${_escapeWifi(password)}$hidden;;';
      case QrFormat.email:
        if (email.trim().isEmpty) return '';
        final params = <String>[
          if (subject.trim().isNotEmpty) 'subject=${Uri.encodeComponent(subject.trim())}',
        ];
        final query = params.isEmpty ? '' : '?${params.join('&')}';
        return 'mailto:${email.trim()}$query';
      case QrFormat.sms:
        if (phoneNumber.trim().isEmpty) return '';
        final body = smsBody.trim();
        return 'SMSTO:${phoneNumber.trim()}:${body.isEmpty ? '' : body}';
      case QrFormat.phone:
        if (phoneNumber.trim().isEmpty) return '';
        return 'tel:${phoneNumber.trim()}';
      case QrFormat.geo:
        if (latitude.trim().isEmpty || longitude.trim().isEmpty) return '';
        return 'geo:${latitude.trim()},${longitude.trim()}';
      case QrFormat.vcard:
        if (contactName.trim().isEmpty) return '';
        final name = contactName.trim();
        final parts = name.split(' ');
        final given = parts.first;
        final family = parts.length > 1 ? parts.sublist(1).join(' ') : '';
        return [
          'BEGIN:VCARD',
          'VERSION:3.0',
          'N:$family;$given;;;',
          'FN:$name',
          if (phoneNumber.trim().isNotEmpty) 'TEL;TYPE=CELL:${phoneNumber.trim()}',
          if (email.trim().isNotEmpty) 'EMAIL:${email.trim()}',
          if (company.trim().isNotEmpty) 'ORG:${company.trim()}',
          'END:VCARD',
        ].join('\n');
    }
  }

  /// Short label shown in history and previews.
  String labelFor(QrFormat format) {
    switch (format) {
      case QrFormat.text:
        return text.trim();
      case QrFormat.url:
        return url.trim();
      case QrFormat.wifi:
        return ssid.trim();
      case QrFormat.email:
        return email.trim();
      case QrFormat.sms:
      case QrFormat.phone:
        return phoneNumber.trim();
      case QrFormat.geo:
        return '${latitude.trim()}, ${longitude.trim()}';
      case QrFormat.vcard:
        return contactName.trim();
    }
  }

  static String _escapeWifi(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,');
}
