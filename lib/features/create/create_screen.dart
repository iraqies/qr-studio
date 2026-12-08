import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/widgets/expressive.dart';
import '../../data/models/qr_entry.dart';
import '../../data/models/qr_format.dart';
import '../../data/repositories/history_repository.dart';

class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key, required this.history});

  final HistoryRepository history;

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  QrFormat _format = QrFormat.text;
  int _level = QrErrorCorrectLevel.M;
  final GlobalKey _qrKey = GlobalKey();
  final Map<String, TextEditingController> _controllers = {};

  static const Map<QrFormat, List<_FieldSpec>> _fields = {
    QrFormat.text: [
      _FieldSpec('text', 'Text', hint: 'Anything you want to encode', maxLines: 3),
    ],
    QrFormat.url: [
      _FieldSpec('url', 'Link', hint: 'example.com or https://...', keyboard: TextInputType.url),
    ],
    QrFormat.wifi: [
      _FieldSpec('ssid', 'Network name', hint: 'My Wi-Fi'),
      _FieldSpec('password', 'Password', hint: 'optional for open networks'),
    ],
    QrFormat.email: [
      _FieldSpec('email', 'Email address', hint: 'you@example.com', keyboard: TextInputType.emailAddress),
      _FieldSpec('subject', 'Subject (optional)'),
    ],
    QrFormat.sms: [
      _FieldSpec('phoneNumber', 'Phone number', keyboard: TextInputType.phone),
      _FieldSpec('smsBody', 'Message', maxLines: 2),
    ],
    QrFormat.phone: [
      _FieldSpec('phoneNumber', 'Phone number', keyboard: TextInputType.phone),
    ],
    QrFormat.geo: [
      _FieldSpec('latitude', 'Latitude', hint: '48.8584', keyboard: TextInputType.numberWithOptions(decimal: true, signed: true)),
      _FieldSpec('longitude', 'Longitude', hint: '2.2945', keyboard: TextInputType.numberWithOptions(decimal: true, signed: true)),
    ],
    QrFormat.vcard: [
      _FieldSpec('contactName', 'Full name', hint: 'Ada Lovelace'),
      _FieldSpec('company', 'Company (optional)'),
      _FieldSpec('phoneNumber', 'Phone (optional)', keyboard: TextInputType.phone),
      _FieldSpec('email', 'Email (optional)', keyboard: TextInputType.emailAddress),
    ],
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String key) =>
      _controllers.putIfAbsent(key, () => TextEditingController());

  QrDraft _draft() {
    String value(String key) => _controllers[key]?.text ?? '';
    return QrDraft()
      ..text = value('text')
      ..url = value('url')
      ..ssid = value('ssid')
      ..password = value('password')
      ..email = value('email')
      ..subject = value('subject')
      ..phoneNumber = value('phoneNumber')
      ..smsBody = value('smsBody')
      ..latitude = value('latitude')
      ..longitude = value('longitude')
      ..contactName = value('contactName')
      ..company = value('company');
  }

  String get _payload => _draft().payloadFor(_format);

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final payload = _payload;
    if (payload.isEmpty) {
      _notify('Fill in the fields first');
      return;
    }
    final draft = _draft();
    final label = draft.labelFor(_format);
    await widget.history.add(QrEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      kind: EntryKind.created,
      format: _format.label,
      content: payload,
      label: label.isEmpty ? _format.label : label,
      createdAt: DateTime.now(),
    ));
    if (mounted) _notify('Saved to history');
  }

  Future<void> _share() async {
    final payload = _payload;
    if (payload.isEmpty) {
      _notify('Nothing to share yet');
      return;
    }
    final boundary = _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 4);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/qrstudio_${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(data.buffer.asUint8List());
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'Made with QR Studio'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final payload = _payload;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create'),
        actions: [
          IconButton(
            tooltip: 'Share PNG',
            onPressed: _share,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: QrFormat.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final format = QrFormat.values[index];
                return ChoiceChip(
                  label: Text(format.label),
                  selected: _format == format,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _format = format),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          ExpressiveCard(
            color: scheme.surfaceContainerLowest,
            child: Center(
              child: RepaintBoundary(
                key: _qrKey,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeIn,
                    child: payload.isEmpty
                        ? SizedBox(
                            key: const ValueKey('placeholder'),
                            width: 200,
                            height: 200,
                            child: Icon(Icons.qr_code_2_rounded, size: 96, color: scheme.outlineVariant),
                          )
                        : QrImageView(
                            key: const ValueKey('code'),
                            data: payload,
                            version: QrVersions.auto,
                            size: 200,
                            errorCorrectionLevel: _level,
                            backgroundColor: Colors.white,
                            eyeStyle: const QrEyeStyle(
                              eyeShape: QrEyeShape.square,
                              color: Colors.black,
                            ),
                            dataModuleStyle: const QrDataModuleStyle(
                              dataModuleShape: QrDataModuleShape.square,
                              color: Colors.black,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (currentChild, previousChildren) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in previousChildren) IgnorePointer(child: child),
                if (currentChild != null) currentChild,
              ],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(animation),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(_format),
              children: [
                for (final spec in _fields[_format]!) ...[
                  TextField(
                    controller: _controllerFor(spec.key),
                    keyboardType: spec.keyboard,
                    maxLines: spec.maxLines,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: spec.label, hintText: spec.hint),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Error correction', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final level in [
                (QrErrorCorrectLevel.L, 'Low'),
                (QrErrorCorrectLevel.M, 'Medium'),
                (QrErrorCorrectLevel.Q, 'Quartile'),
                (QrErrorCorrectLevel.H, 'High'),
              ])
                ChoiceChip(
                  label: Text(level.$2),
                  selected: _level == level.$1,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _level = level.$1),
                ),
            ],
          ),
          const SizedBox(height: 24),
          PressableScale(
            child: FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.bookmark_add_rounded),
              label: const Text('Save to history'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldSpec {
  const _FieldSpec(
    this.key,
    this.label, {
    this.hint = '',
    this.keyboard = TextInputType.text,
    this.maxLines = 1,
  });

  final String key;
  final String label;
  final String hint;
  final TextInputType keyboard;
  final int maxLines;
}
