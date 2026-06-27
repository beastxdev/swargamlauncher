import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:dart_discord_presence/dart_discord_presence.dart';

/// Manages a fixed Discord Rich Presence for the launcher lifecycle.
class DiscordRpcService {
  DiscordRpcService._();

  static final DiscordRpcService instance = DiscordRpcService._();

  static const String _applicationId = '1509139580065026059';
  static const String _activityDetails = 'Playing Swargam Launcher';
  static const String _largeImageKey = 'launcher_logo';
  static const String _largeImageText = 'Swargam Launcher';

  final DiscordRPC _discord = DiscordRPC();

  StreamSubscription<dynamic>? _readySub;
  StreamSubscription<dynamic>? _disconnectedSub;
  StreamSubscription<dynamic>? _errorSub;
  Timer? _reconnectTimer;

  bool _initialized = false;
  bool _isStarting = false;
  bool _isShuttingDown = false;

  Future<void> initialize() async {
    if (_initialized || _isStarting || _isShuttingDown) {
      return;
    }
    if (!_isDesktopSupported) {
      return;
    }

    _isStarting = true;
    _attachEventListeners();
    try {
      await _discord.initialize(_applicationId);
      _initialized = true;
      await _setFixedPresence();
    } on DiscordNotRunningException {
      _scheduleReconnect();
    } on DiscordConnectionException catch (error, stackTrace) {
      _log('Discord RPC connection failed: ${error.message}', stackTrace);
      _scheduleReconnect();
    } catch (error, stackTrace) {
      _log('Unexpected Discord RPC initialize error: $error', stackTrace);
      _scheduleReconnect();
    } finally {
      _isStarting = false;
    }
  }

  Future<void> dispose() async {
    _isShuttingDown = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    await _readySub?.cancel();
    await _disconnectedSub?.cancel();
    await _errorSub?.cancel();
    _readySub = null;
    _disconnectedSub = null;
    _errorSub = null;

    if (_initialized) {
      try {
        await _discord.clearPresence();
        await _discord.dispose();
      } catch (error, stackTrace) {
        _log('Error while disposing Discord RPC: $error', stackTrace);
      }
    }

    _initialized = false;
    _isShuttingDown = false;
  }

  bool get _isDesktopSupported =>
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
      DiscordRPC.isAvailable;

  void _attachEventListeners() {
    _readySub ??= _discord.onReady.listen((_) async {
      try {
        await _setFixedPresence();
      } catch (error, stackTrace) {
        _log('Failed to set Discord presence on ready: $error', stackTrace);
      }
    });

    _disconnectedSub ??= _discord.onDisconnected.listen((_) {
      _initialized = false;
      if (_isShuttingDown) {
        return;
      }
      _scheduleReconnect();
    });

    _errorSub ??= _discord.onError.listen((event) {
      _log('Discord RPC error: ${event.message}');
    });
  }

  Future<void> _setFixedPresence() async {
    if (!_discord.isConnected) {
      return;
    }
    await _discord.setPresence(
      DiscordPresence(
        type: DiscordActivityType.playing,
        details: _activityDetails,
        largeAsset: const DiscordAsset(
          key: _largeImageKey,
          text: _largeImageText,
        ),
      ),
    );
  }

  void _scheduleReconnect() {
    if (_reconnectTimer?.isActive ?? false) {
      return;
    }
    _reconnectTimer = Timer(const Duration(seconds: 15), () async {
      _reconnectTimer = null;
      if (_isShuttingDown) {
        return;
      }
      await initialize();
    });
  }

  void _log(String message, [StackTrace? stackTrace]) {
    developer.log(
      message,
      name: 'DiscordRpcService',
      error: message,
      stackTrace: stackTrace,
    );
  }
}
