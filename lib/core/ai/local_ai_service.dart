import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/productivity/productivity_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// User-controlled privacy & persona settings for the Phase 9 Local AI Assistant.
class AiAssistantConfig {
  const AiAssistantConfig({
    this.assistantName = 'Mesh',
    this.personality = 'Calm, concise personal companion',
    this.allowHealthContext = false,
    this.allowNotesContext = false,
    this.allowNotificationsContext = false,
    this.ollamaModel = 'qwen2.5:1.5b',
  });

  final String assistantName;
  final String personality;
  final bool allowHealthContext;
  final bool allowNotesContext;
  final bool allowNotificationsContext;
  final String ollamaModel;

  AiAssistantConfig copyWith({
    String? assistantName,
    String? personality,
    bool? allowHealthContext,
    bool? allowNotesContext,
    bool? allowNotificationsContext,
    String? ollamaModel,
  }) {
    return AiAssistantConfig(
      assistantName: assistantName ?? this.assistantName,
      personality: personality ?? this.personality,
      allowHealthContext: allowHealthContext ?? this.allowHealthContext,
      allowNotesContext: allowNotesContext ?? this.allowNotesContext,
      allowNotificationsContext:
          allowNotificationsContext ?? this.allowNotificationsContext,
      ollamaModel: ollamaModel ?? this.ollamaModel,
    );
  }

  Map<String, dynamic> toJson() => {
    'assistantName': assistantName,
    'personality': personality,
    'allowHealthContext': allowHealthContext,
    'allowNotesContext': allowNotesContext,
    'allowNotificationsContext': allowNotificationsContext,
    'ollamaModel': ollamaModel,
  };

  factory AiAssistantConfig.fromJson(Map<String, dynamic> json) {
    return AiAssistantConfig(
      assistantName: json['assistantName']?.toString() ?? 'Mesh',
      personality:
          json['personality']?.toString() ?? 'Calm, concise personal companion',
      allowHealthContext: json['allowHealthContext'] == true,
      allowNotesContext: json['allowNotesContext'] == true,
      allowNotificationsContext: json['allowNotificationsContext'] == true,
      ollamaModel: json['ollamaModel']?.toString() ?? 'qwen2.5:1.5b',
    );
  }
}

/// Structured schema-validated tool action proposed by the AI or deterministic
/// command engine. Sensitive or destructive actions require explicit confirmation.
class ProposedAssistantAction {
  const ProposedAssistantAction({
    required this.toolName,
    required this.summary,
    required this.parameters,
    this.requiresConfirmation = true,
  });

  final String toolName;
  final String summary;
  final Map<String, dynamic> parameters;
  final bool requiresConfirmation;
}

class AssistantReply {
  const AssistantReply({
    required this.text,
    required this.providerName,
    this.proposedAction,
  });

  final String text;
  final String providerName;
  final ProposedAssistantAction? proposedAction;
}

/// Replaceable inference-provider abstraction.
abstract class LocalAiProvider {
  String get name;
  Future<bool> isAvailable();
  Future<String?> generate({
    required String systemPrompt,
    required String userPrompt,
  });
}

/// Local desktop Ollama provider strictly bound to loopback `127.0.0.1:11434`.
/// NEVER exposed to LAN interfaces.
class OllamaLoopbackProvider implements LocalAiProvider {
  OllamaLoopbackProvider({required this.getModel});

  final String Function() getModel;

  @override
  String get name => 'Local Ollama (${getModel()})';

  @override
  Future<bool> isAvailable() async {
    if (!Platform.isLinux && !Platform.isWindows && !Platform.isMacOS) {
      return false;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:11434/api/tags'),
      );
      final res = await req.close().timeout(const Duration(seconds: 2));
      return res.statusCode == HttpStatus.ok;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String?> generate({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.postUrl(
        Uri.parse('http://127.0.0.1:11434/api/generate'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'model': getModel(),
          'system': systemPrompt,
          'prompt': userPrompt,
          'stream': false,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != HttpStatus.ok) return null;
      final body =
          jsonDecode(await utf8.decodeStream(res)) as Map<String, dynamic>;
      return body['response']?.toString().trim();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Phase 9: Privacy-first Local AI Assistant service combining deterministic
/// offline commands, localhost Ollama, and authorized peer-assisted inference.
class LocalAiService {
  LocalAiService({
    required AppDatabase database,
    required this._productivity,
    required this._ecosystem,
    required this._discovery,
    required this._getLocalIdentity,
  }) : _db = database {
    _ollama = OllamaLoopbackProvider(getModel: () => _config.ollamaModel);
  }

  static const String _prefAiConfig = 'ai_assistant_config_v1';

  final AppDatabase _db;
  final ProductivityService _productivity;
  final EcosystemSyncService _ecosystem;
  final UdpDiscoveryService _discovery;
  final LocalDeviceIdentity Function() _getLocalIdentity;
  late final OllamaLoopbackProvider _ollama;
  final Map<String, DateTime> _seenNonces = <String, DateTime>{};

  AiAssistantConfig _config = const AiAssistantConfig();
  AiAssistantConfig get config => _config;

  Future<void> init() async {
    final raw = await _db.getPreference(_prefAiConfig);
    if (raw != null && raw.isNotEmpty) {
      try {
        _config = AiAssistantConfig.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
  }

  Future<void> updateConfig(AiAssistantConfig next) async {
    _config = next;
    await _db.setPreference(_prefAiConfig, jsonEncode(next.toJson()));
  }

  Future<AssistantReply> respond(String prompt) async {
    final clean = prompt.trim();
    final lower = clean.toLowerCase();

    if (lower.startsWith('add task ') ||
        lower.startsWith('create task ') ||
        lower.startsWith('task: ') ||
        lower.startsWith('టాస్క్ ')) {
      final title = clean
          .replaceFirst(
            RegExp(
              r'^(add task|create task|task:|టాస్క్)\s+',
              caseSensitive: false,
            ),
            '',
          )
          .trim();
      if (title.isNotEmpty) {
        return AssistantReply(
          text: 'Ready to create task "$title". Confirm to save it locally.',
          providerName: 'Deterministic Engine',
          proposedAction: ProposedAssistantAction(
            toolName: 'create_task',
            summary: 'Create task: "$title"',
            parameters: {'title': title},
            requiresConfirmation: true,
          ),
        );
      }
    }

    if (lower.startsWith('create goal ') || lower.startsWith('add goal ')) {
      final raw = clean
          .replaceFirst(
            RegExp(r'^(create goal|add goal)\s+', caseSensitive: false),
            '',
          )
          .trim();
      final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(raw);
      final target = double.tryParse(numMatch?.group(1) ?? '') ?? 10.0;
      return AssistantReply(
        text: 'Ready to create goal "$raw" (target $target). Confirm to add.',
        providerName: 'Deterministic Engine',
        proposedAction: ProposedAssistantAction(
          toolName: 'create_goal',
          summary: 'Create goal: "$raw" (target $target)',
          parameters: {'title': raw, 'targetValue': target},
          requiresConfirmation: true,
        ),
      );
    }

    if (lower.startsWith('note ') ||
        lower.startsWith('quick note ') ||
        lower.startsWith('save note ')) {
      final content = clean
          .replaceFirst(
            RegExp(r'^(quick note|save note|note)\s+', caseSensitive: false),
            '',
          )
          .trim();
      return AssistantReply(
        text: 'Ready to save quick note: "$content".',
        providerName: 'Deterministic Engine',
        proposedAction: ProposedAssistantAction(
          toolName: 'create_note',
          summary: 'Save quick note',
          parameters: {'title': 'Quick Note', 'content': content},
          requiresConfirmation: true,
        ),
      );
    }

    if (lower.startsWith('remind me ')) {
      final body = clean.substring('remind me '.length).trim();
      final inMinMatch = RegExp(r'in\s+(\d+)\s*m').firstMatch(lower);
      final mins = int.tryParse(inMinMatch?.group(1) ?? '') ?? 15;
      final trigger = DateTime.now().add(Duration(minutes: mins));
      return AssistantReply(
        text: 'Ready to schedule reminder "$body" in $mins minutes.',
        providerName: 'Deterministic Engine',
        proposedAction: ProposedAssistantAction(
          toolName: 'create_reminder',
          summary: 'Remind "$body" in ${mins}m',
          parameters: {
            'title': body,
            'scheduledAtIso': trigger.toIso8601String(),
          },
          requiresConfirmation: true,
        ),
      );
    }

    if (lower.contains('summary') ||
        lower.contains('my day') ||
        lower.contains('సారాంశం')) {
      return AssistantReply(
        text: await buildDeterministicDailySummary(),
        providerName: 'Deterministic Engine',
      );
    }

    if (lower.contains('step') ||
        lower.contains('walk') ||
        lower.contains('అడుగులు')) {
      if (!_config.allowHealthContext) {
        return const AssistantReply(
          text: 'Health data is excluded from AI context by default. Enable "Allow Health Context" in Assistant privacy settings to include your live step count.',
          providerName: 'Deterministic Engine (Privacy Guard)',
        );
      }
      final h = _ecosystem.currentState.primaryHealth;
      if (h == null || !h.permissionGranted) {
        return const AssistantReply(
          text: 'No active step counter data is available yet.',
          providerName: 'Deterministic Engine',
        );
      }
      return AssistantReply(
        text:
            'Today you have ${h.todaySteps} steps (${(h.goalProgress * 100).toStringAsFixed(0)}% of your ${h.dailyStepGoal} step goal) via ${h.source}.',
        providerName: 'Deterministic Engine',
      );
    }

    if (lower.contains('battery') ||
        lower.contains('device') ||
        lower.contains('status')) {
      final eco = _ecosystem.currentState;
      final lines = <String>[];
      if (eco.localTelemetry != null) {
        final t = eco.localTelemetry!;
        lines.add(
          '• ${t.displayName}: ${t.batteryPercent ?? '--'}% (${t.batteryStatus ?? 'N/A'}), RAM ${(t.usedMemoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB',
        );
      }
      for (final t in eco.remoteTelemetry.values) {
        lines.add(
          '• ${t.displayName}: ${t.batteryPercent ?? '--'}% (${t.batteryStatus ?? 'N/A'}), ${t.osVersion}',
        );
      }
      return AssistantReply(
        text: lines.isEmpty
            ? 'No live device telemetry collected yet.'
            : 'Live Device Status:\n${lines.join('\n')}',
        providerName: 'Deterministic Engine',
      );
    }

    final contextPrompt = await _buildPrivacyScopedSystemPrompt();
    if (await _ollama.isAvailable()) {
      final reply = await _ollama.generate(
        systemPrompt: contextPrompt,
        userPrompt: clean,
      );
      if (reply != null && reply.isNotEmpty) {
        return AssistantReply(text: reply, providerName: _ollama.name);
      }
    }

    if (Platform.isAndroid) {
      final peerReply = await _tryPeerAssistedInference(
        systemPrompt: contextPrompt,
        userPrompt: clean,
      );
      if (peerReply != null) return peerReply;
    }

    return AssistantReply(
      text:
          'I am ${_config.assistantName} running in 100% offline deterministic mode (no local LLM active right now).\n\n'
          'Try commands like:\n'
          '• "add task Finish lab report"\n'
          '• "create goal Read 30 pages"\n'
          '• "note Ideas for MeshDrop"\n'
          '• "remind me Stretch in 20m"\n'
          '• "summarize my day" / "device status" / "how many steps"',
      providerName: 'Deterministic Engine',
    );
  }

  Future<String> executeConfirmedAction(ProposedAssistantAction action) async {
    switch (action.toolName) {
      case 'create_task':
        final title = action.parameters['title']?.toString().trim() ?? '';
        if (title.isEmpty) return 'Cancelled: empty task title.';
        await _productivity.createTask(title: title);
        return 'Task "$title" created.';
      case 'create_goal':
        final title = action.parameters['title']?.toString().trim() ?? '';
        final target =
            (action.parameters['targetValue'] as num?)?.toDouble() ?? 10.0;
        await _productivity.createGoal(title: title, targetValue: target);
        return 'Goal "$title" created.';
      case 'create_note':
        final title = action.parameters['title']?.toString() ?? 'Quick Note';
        final content = action.parameters['content']?.toString() ?? '';
        await _productivity.createNote(
          title: title,
          content: content,
          noteType: 'quick',
        );
        return 'Quick note saved.';
      case 'create_reminder':
        final title = action.parameters['title']?.toString() ?? 'Reminder';
        final at =
            DateTime.tryParse(
              action.parameters['scheduledAtIso']?.toString() ?? '',
            ) ??
            DateTime.now().add(const Duration(minutes: 15));
        await _productivity.createReminder(title: title, scheduledAt: at);
        return 'Reminder "$title" scheduled.';
      default:
        return 'Unsupported action: ${action.toolName}';
    }
  }

  Future<String> buildDeterministicDailySummary() async {
    final tasks = await _db.getAllTasks(includeDeleted: false);
    final openTasks = tasks.where((t) => !t.completed).toList();
    final completedToday = tasks
        .where(
          (t) =>
              t.completed &&
              t.completedAt != null &&
              HabitItem.dateIso(t.completedAt!) ==
                  HabitItem.dateIso(DateTime.now()),
        )
        .length;
    final habits = await _db.getAllHabits(includeDeleted: false);
    final habitsDoneToday = habits
        .where((h) => h.isCompletedOn(DateTime.now()))
        .length;
    final goals = await _db.getAllGoals(includeDeleted: false);
    final buf = StringBuffer()
      ..writeln('Daily Summary (${HabitItem.dateIso(DateTime.now())})')
      ..writeln(
        '• Tasks: ${openTasks.length} open, $completedToday completed today',
      )
      ..writeln(
        '• Habits: $habitsDoneToday / ${habits.length} checked in today',
      )
      ..writeln('• Active goals: ${goals.length}');

    if (_config.allowHealthContext) {
      final h = _ecosystem.currentState.primaryHealth;
      if (h != null && h.permissionGranted) {
        buf.writeln('• Steps: ${h.todaySteps} / ${h.dailyStepGoal}');
      }
    }
    if (_config.allowNotesContext) {
      final notes = await _db.getAllNotes(includeDeleted: false);
      buf.writeln('• Notes saved: ${notes.length}');
    }
    return buf.toString().trim();
  }

  Future<String> _buildPrivacyScopedSystemPrompt() async {
    final memories = await _db.getAiMemories();
    final summary = await buildDeterministicDailySummary();
    final buf = StringBuffer()
      ..writeln(
        'You are ${_config.assistantName}, a local-first personal assistant inside MeshDrop. Personality: ${_config.personality}. Respond concisely in the user language (English or Telugu).',
      )
      ..writeln('Current authorized snapshot:\n$summary');
    if (memories.isNotEmpty) {
      buf.writeln('User-approved memories:');
      for (final m in memories.take(10)) {
        buf.writeln('- ${m.content}');
      }
    }
    if (_config.allowNotesContext) {
      final notes = await _db.getAllNotes(includeDeleted: false);
      if (notes.isNotEmpty) {
        buf.writeln('Authorized recent notes:');
        for (final n in notes.take(5)) {
          buf.writeln(
            '- ${n.title}: ${n.content.length > 160 ? n.content.substring(0, 160) : n.content}',
          );
        }
      }
    }
    return buf.toString();
  }

  Future<AssistantReply?> _tryPeerAssistedInference({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final trusted = await _db.getTrustedDevices();
    final discovered = _discovery.currentState.peers;
    final local = _getLocalIdentity();

    for (final peer in trusted) {
      if (peer.platform == DevicePlatform.android) continue;
      final live = discovered
          .where((d) => d.deviceId == peer.deviceId)
          .firstOrNull;
      final addr = live?.address ?? peer.lastAddress;
      final port = live?.port ?? peer.lastPort;
      if (addr == null || port == null) continue;

      final handle = PinnedHttpClientFactory.createPinned(
        expectedFingerprint: peer.certFingerprint,
        connectionTimeout: const Duration(seconds: 4),
      );
      try {
        final uri = Uri(
          scheme: 'https',
          host: addr,
          port: port,
          path: '/api/v1/ai/complete',
        );
        final bodyBytes = utf8.encode(
          jsonEncode({'systemPrompt': systemPrompt, 'userPrompt': userPrompt}),
        );
        final req = await handle.client
            .postUrl(uri)
            .timeout(const Duration(seconds: 4));
        req.headers.contentType = ContentType.json;
        final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toString();
        final nonce = DeviceIdentityService.generateNonce();
        final bodySha = DeviceIdentityService.computeBodySha256(bodyBytes);
        final material = DeviceIdentityService.buildAuthSignatureMaterial(
          method: 'POST',
          path: '/api/v1/ai/complete',
          timestampMs: ts,
          nonce: nonce,
          bodySha256: bodySha,
        );
        final sig = DeviceIdentityService.signPayload(local, material);
        req.headers.set(ProtocolConstants.authDeviceIdHeader, local.deviceId);
        req.headers.set(ProtocolConstants.authTimestampHeader, ts);
        req.headers.set(ProtocolConstants.authNonceHeader, nonce);
        req.headers.set(ProtocolConstants.authSignatureHeader, sig);
        req.add(bodyBytes);
        final res = await req.close().timeout(const Duration(seconds: 30));
        if (handle.getMismatchException() == null &&
            res.statusCode == HttpStatus.ok) {
          final json =
              jsonDecode(await utf8.decodeStream(res)) as Map<String, dynamic>;
          final text = json['response']?.toString().trim();
          if (text != null && text.isNotEmpty) {
            return AssistantReply(
              text: text,
              providerName: 'Peer-Assisted (${peer.displayName})',
            );
          }
        }
      } catch (_) {
      } finally {
        handle.close(force: true);
      }
    }
    return null;
  }

  Future<void> handlePeerAiRequest(HttpRequest request) async {
    final bodyBytes = <int>[];
    await for (final chunk in request) {
      bodyBytes.addAll(chunk);
      if (bodyBytes.length > 128 * 1024) {
        request.response.statusCode = HttpStatus.requestEntityTooLarge;
        await request.response.close();
        return;
      }
    }
    final deviceId = request.headers.value(
      ProtocolConstants.authDeviceIdHeader,
    );
    final tsRaw = request.headers.value(ProtocolConstants.authTimestampHeader);
    final nonce = request.headers.value(ProtocolConstants.authNonceHeader);
    final sig = request.headers.value(ProtocolConstants.authSignatureHeader);
    if (deviceId == null ||
        tsRaw == null ||
        nonce == null ||
        nonce.length < 16 ||
        sig == null) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    final tsMs = int.tryParse(tsRaw);
    if (tsMs == null) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    final nowUtc = DateTime.now().toUtc();
    if (nowUtc
            .difference(DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true))
            .abs() >
        ProtocolConstants.maxRequestClockSkew) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    final cutoff = nowUtc.subtract(ProtocolConstants.maxRequestClockSkew);
    _seenNonces.removeWhere((_, seen) => seen.isBefore(cutoff));
    final nonceKey = '$deviceId:$nonce';
    if (_seenNonces.containsKey(nonceKey)) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    final peer = await _db.getTrustedDevice(deviceId);
    final bodySha = DeviceIdentityService.computeBodySha256(bodyBytes);
    final material = DeviceIdentityService.buildAuthSignatureMaterial(
      method: request.method,
      path: request.uri.path,
      timestampMs: tsRaw,
      nonce: nonce,
      bodySha256: bodySha,
    );
    if (peer == null ||
        peer.certPem == null ||
        !DeviceIdentityService.verifyPayloadWithCertPem(
          certPem: peer.certPem!,
          expectedFingerprint: peer.certFingerprint,
          payload: material,
          signatureBase64: sig,
        )) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    _seenNonces[nonceKey] = nowUtc;

    final allowed = await _db.isPeerPermissionEnabled(
      peer.deviceId,
      CapabilityRegistry.localAiAssistV1,
    );
    if (!allowed) {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'error': 'permission_denied'}));
      await request.response.close();
      return;
    }

    final json = jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
    final reply = await _ollama.generate(
      systemPrompt: json['systemPrompt']?.toString() ?? '',
      userPrompt: json['userPrompt']?.toString() ?? '',
    );
    if (reply == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'error': 'ollama_unavailable'}));
      await request.response.close();
      return;
    }
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({'response': reply}));
    await request.response.close();
  }
}
