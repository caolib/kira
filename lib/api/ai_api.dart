import 'dart:convert';

import 'package:dio/dio.dart';

import '../utils/app_dio.dart';
import 'ai_settings.dart';

export 'ai_settings.dart';

part 'ai_api_parts/ai_api_client.dart';

class AiMessage {
  final String role;
  final String content;
  final String? reasoningContent;

  const AiMessage({
    required this.role,
    required this.content,
    this.reasoningContent,
  });

  factory AiMessage.fromJson(Map<String, dynamic> json) => AiMessage(
    role: json['role'] as String? ?? 'user',
    content: json['content'] as String? ?? '',
    reasoningContent:
        json['reasoningContent'] as String? ??
        json['reasoning_content'] as String?,
  );

  Map<String, dynamic> toJson({bool includeReasoning = false}) => {
    'role': role,
    'content': content,
    if (includeReasoning && reasoningContent?.trim().isNotEmpty == true)
      'reasoningContent': reasoningContent,
  };
}

class AiStreamChunk {
  final String text;
  final bool isReasoning;

  const AiStreamChunk({required this.text, this.isReasoning = false});
}
