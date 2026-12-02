// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:convert';
import 'dart:io';

// #############################################################################

/// Reads the `scripts` section of the `package.json` in [directory].
///
/// Returns a map of script name to command line. Returns an empty map when
/// there is no `package.json`, it cannot be parsed, it is not a JSON object,
/// or it declares no `scripts`.
Map<String, String> readNpmScripts(Directory directory) {
  final file = File('${directory.path}/package.json');
  if (!file.existsSync()) {
    return const {};
  }
  try {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic>) {
      return const {};
    }
    final scripts = decoded['scripts'];
    if (scripts is! Map) {
      return const {};
    }
    final result = <String, String>{};
    scripts.forEach((key, value) {
      result[key.toString()] = value.toString();
    });
    return result;
  } catch (_) {
    return const {};
  }
}

// .............................................................................
/// Whether the `package.json` in [directory] declares an npm script named
/// [name].
bool hasNpmScript(Directory directory, String name) =>
    readNpmScripts(directory).containsKey(name);

// .............................................................................
/// The scripts npm and pnpm run around a `publish`, unless it is given
/// `--ignore-scripts`.
const List<String> npmPublishLifecycleScripts = <String>[
  'prepublishOnly',
  'prepublish',
  'prepack',
  'prepare',
  'postpack',
  'publish',
  'postpublish',
];

// .............................................................................
/// Whether the publish lifecycle of the package in [directory] does nothing
/// but test and build, so a caller can run the two itself and publish with
/// `--ignore-scripts`:
///
/// - its only publish script is `prepublishOnly` (or the older `prepublish`)
///   and it runs `build`,
/// - `build` has no `postbuild`, and a `prebuild` runs `test`.
///
/// Anything else around the publish — a `prepack`, a `prepare`, a
/// `prebuild` that also generates code — keeps the package manager's own
/// lifecycle.
bool publishLifecycleOnlyTestsAndBuilds(Directory directory) {
  final scripts = readNpmScripts(directory);
  final publishScripts = npmPublishLifecycleScripts.where(scripts.containsKey);
  if (publishScripts.length != 1) {
    return false;
  }
  final publishScript = publishScripts.single;
  return (publishScript == 'prepublishOnly' || publishScript == 'prepublish') &&
      runsNpmScript(scripts[publishScript]!, 'build') &&
      _buildHooksOnlyTest(scripts);
}

// .............................................................................
/// Whether the hooks around the `build` script of the package in
/// [directory] do nothing but test: no `postbuild`, and a `prebuild`, if
/// any, runs `test`. Then `build` can run without them where the tests run
/// anyway.
bool buildHooksOnlyTest(Directory directory) =>
    _buildHooksOnlyTest(readNpmScripts(directory));

bool _buildHooksOnlyTest(Map<String, String> scripts) {
  final prebuild = scripts['prebuild'];
  return !scripts.containsKey('postbuild') &&
      (prebuild == null || runsNpmScript(prebuild, 'test'));
}

// .............................................................................
/// Whether [command] does nothing but run the npm script [script]:
/// `pnpm <script>`, `yarn <script>` and `<pm> run <script>` for pnpm, yarn
/// and npm (also `run-script`). npm runs only a few scripts without `run` —
/// `npm test` (or `npm t`), `npm start`, `npm stop`, `npm restart`; an
/// `npm build` runs no script at all.
bool runsNpmScript(String command, String script) {
  final words = command.trim().split(RegExp(r'\s+'));
  final manager = words.first;
  if (!const {'pnpm', 'yarn', 'npm'}.contains(manager)) {
    return false;
  }
  if (words.length == 3) {
    return (words[1] == 'run' || words[1] == 'run-script') &&
        words[2] == script;
  }
  if (words.length != 2) {
    return false;
  }
  if (manager != 'npm') {
    return words[1] == script;
  }
  return (_npmDirectScripts[script] ?? const <String>{}).contains(words[1]);
}

/// The scripts npm runs without `run`, each with the words that name it.
const Map<String, Set<String>> _npmDirectScripts = {
  'test': {'test', 't', 'tst'},
  'start': {'start'},
  'stop': {'stop'},
  'restart': {'restart'},
};

// .............................................................................
/// The names of every dependency the `package.json` in [directory] declares —
/// `dependencies`, `devDependencies`, `peerDependencies` and
/// `optionalDependencies`.
///
/// Returns an empty set when there is no `package.json`, it cannot be parsed,
/// or it is not a JSON object. Callers use this to act only on packages a
/// repository really has: installing one it never declared would add it.
Set<String> readNpmDependencyNames(Directory directory) {
  final file = File('${directory.path}/package.json');
  if (!file.existsSync()) {
    return const {};
  }
  try {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic>) {
      return const {};
    }
    final result = <String>{};
    for (final section in const <String>[
      'dependencies',
      'devDependencies',
      'peerDependencies',
      'optionalDependencies',
    ]) {
      final entries = decoded[section];
      if (entries is Map) {
        result.addAll(entries.keys.map((key) => key.toString()));
      }
    }
    return result;
  } catch (_) {
    return const {};
  }
}

// .............................................................................
/// Whether the `package.json` in [directory] sets `"private": true`.
///
/// npm and pnpm refuse to publish a package marked private, so gg's
/// publish-related checks treat such a package as exempt from the
/// `prepublishOnly` requirement.
///
/// Returns `false` when there is no `package.json`, it cannot be parsed, it is
/// not a JSON object, or `private` is absent or anything other than the JSON
/// boolean `true`.
bool isPrivateNpmPackage(Directory directory) {
  final file = File('${directory.path}/package.json');
  if (!file.existsSync()) {
    return false;
  }
  try {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic>) {
      return false;
    }
    return decoded['private'] == true;
  } catch (_) {
    return false;
  }
}
