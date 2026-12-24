import 'dart:convert';
import 'dart:io';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class AppSettings extends Equatable {
  final ThemeMode themeMode;

  /// Bán kính lọc Radar SOS (km). Giá trị `0` nghĩa là không giới hạn.
  final double radarRadiusKm;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.radarRadiusKm = 5.0,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    double? radarRadiusKm,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      radarRadiusKm: radarRadiusKm ?? this.radarRadiusKm,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'radarRadiusKm': radarRadiusKm,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final modeName = json['themeMode']?.toString() ?? 'system';
    final themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => ThemeMode.system,
    );
    final radius = (json['radarRadiusKm'] as num?)?.toDouble() ?? 5.0;
    return AppSettings(themeMode: themeMode, radarRadiusKm: radius);
  }

  @override
  List<Object?> get props => [themeMode, radarRadiusKm];
}

abstract class AppSettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

/// Lưu trữ cài đặt nhẹ bằng file JSON cục bộ qua `path_provider` (không cần package thừa).
class LocalFileAppSettingsRepository implements AppSettingsRepository {
  final String _fileName;

  LocalFileAppSettingsRepository({String fileName = 'paw_sos_settings.json'})
      : _fileName = fileName;

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  @override
  Future<AppSettings> load() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) return const AppSettings();
      final raw = await file.readAsString();
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
      return const AppSettings();
    } catch (_) {
      return const AppSettings();
    }
  }

  @override
  Future<void> save(AppSettings settings) async {
    try {
      final file = await _getFile();
      await file.writeAsString(json.encode(settings.toJson()));
    } catch (_) {}
  }
}
