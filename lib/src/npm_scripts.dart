// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:convert';
import 'dart:io';

import 'package:gg_lang/src/type_script_package_manager.dart';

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
  final publishScripts = _publishLifecycleScripts.where(scripts.containsKey);
  if (publishScripts.length != 1) {
    return false;
  }
  final publishScript = publishScripts.single;
  return (publishScript == 'prepublishOnly' || publishScript == 'prepublish') &&
      _runsNpmScript(scripts[publishScript]!, 'build') &&
      _buildHooksOnlyTest(scripts);
}

// .............................................................................
/// The argv that runs the `build` script of the package in [directory]
/// without the tests its `prebuild` runs, for a caller that runs the tests
/// on its own: the plain `<pm> run build` without a `prebuild`, and `build`
/// without its hooks ([TypeScriptPackageManager.runCommandWithoutHooks])
/// when they do nothing but test.
///
/// Null when the build cannot leave the tests out: the `prebuild` does
/// more than test, a `postbuild` would be lost with it, or the package
/// manager cannot leave the hooks out.
({String executable, List<String> args})? buildCommandWithoutTests(
  Directory directory,
) {
  final scripts = readNpmScripts(directory);
  final manager = detectTypeScriptPackageManager(directory);
  if (!scripts.containsKey('prebuild')) {
    return manager.runCommand('build');
  }
  return _buildHooksOnlyTest(scripts)
      ? manager.runCommandWithoutHooks('build')
      : null;
}

// .............................................................................
/// The scripts npm and pnpm run around a `publish`, unless it is given
/// `--ignore-scripts`.
const List<String> _publishLifecycleScripts = <String>[
  'prepublishOnly',
  'prepublish',
  'prepack',
  'prepare',
  'postpack',
  'publish',
  'postpublish',
];

/// Whether the hooks around `build` in [scripts] do nothing but test: no
/// `postbuild`, and a `prebuild`, if any, runs `test`.
bool _buildHooksOnlyTest(Map<String, String> scripts) {
  final prebuild = scripts['prebuild'];
  return !scripts.containsKey('postbuild') &&
      (prebuild == null || _runsNpmScript(prebuild, 'test'));
}

/// Whether [command] does nothing but run the npm script [script]:
/// `<pm> <script>` or `<pm> run <script>` (also `run-script`). npm runs only
/// `test` without `run` (also as `npm t`); an `npm build` runs no script.
bool _runsNpmScript(String command, String script) {
  final words = command.trim().split(RegExp(r'\s+'));
  final manager = words.first;
  if (!TypeScriptPackageManager.values.any((m) => m.executable == manager)) {
    return false;
  }
  return switch (words.length) {
    3 => (words[1] == 'run' || words[1] == 'run-script') && words[2] == script,
    2 when manager == 'npm' =>
      script == 'test' && const {'test', 't', 'tst'}.contains(words[1]),
    2 => words[1] == script,
    _ => false,
  };
}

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
