import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'binary_lookup.dart';
import 'process_runner.dart';
import 'restore/restore_models.dart';

/// Abstraction over the spawned `idevicerestore` process, so the controller
/// state machine is testable with scripted line streams.
abstract interface class RestoreProcess {
  Stream<String> get lines;
  Future<int> get exitCode;
  bool kill();
}

class ProcessRestoreProcess implements RestoreProcess {
  ProcessRestoreProcess(Process process)
    : _process = process,
      lines = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter());

  final Process _process;

  @override
  final Stream<String> lines;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  bool kill() => _process.kill();
}

/// Client of the external `idevicerestore` tool (LGPL-2.1, separate
/// process — THIRD_PARTY.md). Parsing only: download, integrity and SHSH
/// checks are performed by the tool itself (Apple-signed versions only).
class IdeviceRestoreClient {
  IdeviceRestoreClient({
    ProcessRunner? runner,
    Future<String?> Function(String binary)? resolveBinary,
  }) : _runner = runner ?? const ProcessRunner(),
       _resolveBinary =
           resolveBinary ??
           ((binary) => BinaryLookup.resolve(
             binary,
             probeArguments: const ['--version'],
             runner: runner ?? const ProcessRunner(),
           ));

  final ProcessRunner _runner;
  final Future<String?> Function(String binary) _resolveBinary;

  Future<String?> resolve() => _resolveBinary('idevicerestore');

  /// `idevicerestore --latest [-u <udid>]` → the version Apple signs now.
  Future<FirmwareVersion?> latest({String? udid}) async {
    final binary = await resolve();
    if (binary == null) return null;
    final stdout = await _runner.run(binary, [
      '--latest',
      if (udid != null) ...['-u', udid],
    ]);
    return parseLatest(stdout);
  }

  /// Starts the restore; [source] is an IPSW file path or a download URL
  /// (idevicerestore handles the download with its own resume/cache and
  /// verifies BuildManifest signatures before writing anything).
  Future<RestoreProcess> start({
    required String source,
    required RestoreMode mode,
    String? udid,
  }) async {
    final binary = await resolve();
    if (binary == null) {
      throw const RestoreFailure(RestoreErrorKind.generic, detail: 'binary');
    }
    final process = await Process.start(binary, [
      if (udid != null) ...['-u', udid],
      // The default mode of idevicerestore IS update (keep data); only the
      // erase needs the explicit flag.
      if (mode == RestoreMode.erase) '--erase',
      // The `latest` marker runs the tool in its --latest mode: it resolves
      // the signed version, downloads the IPSW (with its own cache/resume)
      // and restores — no explicit file argument.
      if (source == 'latest') '--latest' else source,
    ]);
    return ProcessRestoreProcess(process);
  }

  /// `idevicerestore --latest`: `Latest version: 18.1.0 (build 22B83)`.
  static FirmwareVersion? parseLatest(String? stdout) {
    if (stdout == null) return null;
    final match = RegExp(
      r'Latest version:\s*([0-9]+(?:\.[0-9]+)*)\s*(?:\(([^)]+)\))?',
    ).firstMatch(stdout);
    if (match == null) return null;
    return FirmwareVersion(version: match.group(1)!, build: match.group(2));
  }

  /// Maps one stdout line to (phase, percent) — null when the line carries
  /// no progress. The keyword table follows idevicerestore's output; an
  /// unknown line never resets progress (closed protocol tolerance).
  static (RestorePhase, int?)? parseProgress(String line) {
    final percent = RegExp(r'(\d+(?:\.\d+)?)\s*%').firstMatch(line);
    final value = percent == null
        ? null
        : double.parse(percent.group(1)!).round().clamp(0, 100);
    final l = line.toLowerCase();
    RestorePhase? phase;
    if (l.contains('downloading')) {
      phase = RestorePhase.downloading;
    } else if (l.contains('extracting')) {
      phase = RestorePhase.extracting;
    } else if (l.contains('waiting for') && l.contains('recovery')) {
      phase = RestorePhase.enteringRecovery;
    } else if (l.contains('verif')) {
      phase = RestorePhase.verifying;
    } else if (l.contains('sending') || l.contains('uploading')) {
      phase = RestorePhase.restoring;
    } else if (l.contains('restoring') || l.contains('restoring the device')) {
      phase = RestorePhase.restoring;
    } else if (l.contains('baseband')) {
      phase = RestorePhase.updatingBaseband;
    } else if (l.contains('formatting') || l.contains('erasing')) {
      phase = RestorePhase.restoring;
    } else if (l.contains('done') || l.contains('success')) {
      phase = RestorePhase.finishing;
    }
    if (phase == null && value == null) return null;
    return (phase ?? RestorePhase.restoring, value);
  }

  /// Typed failure from stderr/stdout tails (spec: clear messages with
  /// recommendations). Returns null for unrecognized output — the caller
  /// falls back to a generic failure at exit; unknown lines must never be
  /// reported as a misleading typed error.
  static RestoreFailure? classifyFailure(String output) {
    final l = output.toLowerCase();
    if (l.contains('shsh') || l.contains('tss')) {
      return const RestoreFailure(RestoreErrorKind.signingRefused);
    }
    if (l.contains('unable to connect') ||
        l.contains('no device') ||
        l.contains('device disconnected') ||
        l.contains('unable to open device') ||
        l.contains('lost connection')) {
      return const RestoreFailure(RestoreErrorKind.usbLost);
    }
    if (l.contains('unable to download') ||
        l.contains('curl') ||
        l.contains('connection timed out') ||
        l.contains('could not resolve')) {
      return const RestoreFailure(RestoreErrorKind.networkError);
    }
    if (l.contains('no matching device') || l.contains('not found')) {
      return const RestoreFailure(RestoreErrorKind.deviceNotFound);
    }
    return null;
  }
}
