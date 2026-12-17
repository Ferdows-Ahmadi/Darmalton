// Run from mobile/ with the debug review target attached.
// JSON commands arrive on stdin. Only the explicitly named emulator is supported.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final serial = args.single;
  if (!RegExp(r'^emulator-[0-9]+$').hasMatch(serial)) {
    throw ArgumentError('An Android emulator is required');
  }
  final location = (await File('tmp/stitch-vm.json').readAsString()).trim();
  final vm = Uri.parse(
    location.startsWith('{') ? jsonDecode(location)['uri'] as String : location,
  );
  if (!{'127.0.0.1', 'localhost', '::1'}.contains(vm.host) ||
      !{'http', 'ws'}.contains(vm.scheme)) {
    throw StateError('A loopback debug VM is required');
  }
  final endpoint = vm.scheme == 'ws'
      ? vm
      : vm.replace(scheme: 'ws', path: '${vm.path}ws');
  final ws = await WebSocket.connect(endpoint.toString());
  var id = 0;
  final pending = <int, Completer<dynamic>>{};
  ws.listen((msg) {
    final d = jsonDecode(msg as String);
    final c = pending.remove(d['id']);
    if (c != null) {
      if (d['error'] != null) {
        c.completeError(StateError('VM service request failed'));
      } else {
        c.complete(d['result']);
      }
    }
  });
  Future<dynamic> rpc(String method, [Map<String, dynamic> params = const {}]) {
    final n = ++id;
    final c = Completer<dynamic>();
    pending[n] = c;
    ws.add(
      jsonEncode({
        'id': n,
        'jsonrpc': '2.0',
        'method': method,
        'params': params,
      }),
    );
    return c.future.timeout(const Duration(seconds: 35));
  }

  Future<void> adb(List<String> command) async {
    if (command.length < 3 ||
        command.first != 'shell' ||
        !(command[1] == 'input' ||
            (command[1] == 'wm' && {'size', 'density'}.contains(command[2])))) {
      throw const FormatException('Unsupported emulator input');
    }
    final p = await Process.run('adb', ['-s', serial, ...command]);
    if (p.exitCode != 0) {
      throw StateError('Emulator command failed: ${command.first}');
    }
  }

  final vmInfo = await rpc('getVM');
  final isolates = vmInfo['isolates'] as List;
  final isolate = isolates.firstWhere(
    (i) => i['name'] == 'main',
    orElse: () => isolates.first,
  )['id'];
  for (var attempt = 0; ; attempt++) {
    final info = await rpc('getIsolate', {'isolateId': isolate});
    if ((info['extensionRPCs'] as List?)?.contains('ext.darmalton.review') ==
        true) {
      break;
    }
    if (attempt == 40) {
      throw StateError(
        'The installed application is not the debug review target',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  final commands =
      jsonDecode(await stdin.transform(utf8.decoder).join()) as List;
  for (final step in commands) {
    final command = Map<String, dynamic>.from(step as Map);
    if (command['action'] != null) {
      final p = {...command}
        ..remove('shot')
        ..remove('wait')
        ..remove('adb');
      final result = await rpc('ext.darmalton.review', {
        'isolateId': isolate,
        ...p,
      });
      if (result['ok'] != true) {
        throw StateError(
          'Review action failed: ${p['action']}, ${result['error']}',
        );
      }
    }
    if (command['adb'] != null) {
      await adb(List<String>.from(command['adb'] as List));
    }
    await Future<void>.delayed(
      Duration(milliseconds: command['wait'] as int? ?? 650),
    );
    if (command['shot'] != null) {
      final shot = command['shot'] as String;
      if (!RegExp(r'^[a-z0-9-]+$').hasMatch(shot)) {
        throw const FormatException('Invalid filename');
      }
      final output = await Process.run('adb', [
        '-s',
        serial,
        'exec-out',
        'screencap',
        '-p',
      ], stdoutEncoding: null);
      final bytes = output.stdout as List<int>;
      if (output.exitCode != 0 ||
          bytes.length < 512 ||
          !List.generate(8, (i) => bytes[i]).asMap().entries.every(
            (v) => v.value == const [137, 80, 78, 71, 13, 10, 26, 10][v.key],
          )) {
        throw StateError('Emulator returned an incomplete screenshot');
      }
      final file = File('../docs/qa/stitch-terracotta/emulator/$shot.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes);
      final state = await rpc('ext.darmalton.review', {
        'isolateId': isolate,
        'action': 'state',
      });
      stdout.writeln('$shot  ${state['route']}');
    }
  }
  await ws.close();
}
