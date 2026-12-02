// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:convert';
import 'dart:io';

import 'package:gg_lang/gg_lang.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('gg_npm_scripts_test_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  group('readNpmScripts', () {
    test('returns the scripts map declared in package.json', () {
      File('${tmp.path}/package.json').writeAsStringSync(
        '{"name":"foo","scripts":{"test":"vitest run","lint":"eslint"}}',
      );
      final scripts = readNpmScripts(tmp);
      expect(scripts, {'test': 'vitest run', 'lint': 'eslint'});
    });

    test('returns an empty map when package.json is missing', () {
      expect(readNpmScripts(tmp), isEmpty);
    });

    test('returns an empty map when package.json has no scripts', () {
      File('${tmp.path}/package.json').writeAsStringSync('{"name":"foo"}');
      expect(readNpmScripts(tmp), isEmpty);
    });

    test('returns an empty map when scripts is not an object', () {
      File('${tmp.path}/package.json').writeAsStringSync('{"scripts":"oops"}');
      expect(readNpmScripts(tmp), isEmpty);
    });

    test('returns an empty map when package.json is not a JSON object', () {
      File('${tmp.path}/package.json').writeAsStringSync('[1,2,3]');
      expect(readNpmScripts(tmp), isEmpty);
    });

    test('returns an empty map when package.json is malformed', () {
      File('${tmp.path}/package.json').writeAsStringSync('{ not json');
      expect(readNpmScripts(tmp), isEmpty);
    });
  });

  group('hasNpmScript', () {
    test('is true when the script exists', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"scripts":{"test":"vitest run"}}');
      expect(hasNpmScript(tmp, 'test'), isTrue);
    });

    test('is false when the script is absent', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"scripts":{"lint":"eslint"}}');
      expect(hasNpmScript(tmp, 'test'), isFalse);
    });
  });

  // Writes a package.json declaring [scripts], next to an optional lock file.
  void writeScripts(Map<String, String> scripts, {String? lockFile}) {
    File('${tmp.path}/package.json')
        .writeAsStringSync(jsonEncode({'scripts': scripts}));
    if (lockFile != null) {
      File('${tmp.path}/$lockFile').writeAsStringSync('');
    }
  }

  group('publishLifecycleOnlyTestsAndBuilds', () {
    bool lifecycleOf(Map<String, String> scripts) {
      writeScripts(scripts);
      return publishLifecycleOnlyTestsAndBuilds(tmp);
    }

    const plain = {
      'test': 'vitest run',
      'build': 'vite build && tsc',
      'prebuild': 'npm run test',
      'prepublishOnly': 'npm run build',
    };

    test('is true when the publish only builds and the build tests', () {
      expect(lifecycleOf(plain), isTrue);
    });

    test('is true without a prebuild', () {
      expect(lifecycleOf({...plain}..remove('prebuild')), isTrue);
    });

    test('accepts the older prepublish', () {
      expect(
        lifecycleOf(
          {...plain}
            ..remove('prepublishOnly')
            ..['prepublish'] = 'pnpm build',
        ),
        isTrue,
      );
    });

    test('accepts every form that runs build and test', () {
      for (final build in [
        'pnpm build',
        'pnpm run build',
        'yarn build',
        'yarn run build',
        'npm run build',
        'npm run-script build',
        '  pnpm   run   build  ',
      ]) {
        expect(
          lifecycleOf({...plain, 'prepublishOnly': build}),
          isTrue,
          reason: build,
        );
      }
      for (final test in ['npm test', 'npm t', 'pnpm test', 'yarn run test']) {
        expect(lifecycleOf({...plain, 'prebuild': test}), isTrue, reason: test);
      }
    });

    test('is false without a publish script', () {
      expect(lifecycleOf({...plain}..remove('prepublishOnly')), isFalse);
    });

    test('is false when another script runs around the publish', () {
      for (final script in ['prepack', 'prepare', 'postpack', 'postpublish']) {
        expect(
          lifecycleOf({...plain, script: 'node x.js'}),
          isFalse,
          reason: script,
        );
      }
    });

    test('is false when the publish script does not just build', () {
      for (final command in [
        'pnpm run build && pnpm test',
        'npm build',
        'pnpm run lint',
        'npx build',
        'pnpm run build --watch',
        'pnpm',
        '',
      ]) {
        expect(
          lifecycleOf({...plain, 'prepublishOnly': command}),
          isFalse,
          reason: command,
        );
      }
    });

    test('is false when the build has a postbuild', () {
      expect(lifecycleOf({...plain, 'postbuild': 'node copy.js'}), isFalse);
    });

    test('is false when the prebuild does more than test', () {
      expect(
        lifecycleOf({...plain, 'prebuild': 'npm run test && node gen.js'}),
        isFalse,
      );
    });

    test('is false without a package.json', () {
      expect(publishLifecycleOnlyTestsAndBuilds(tmp), isFalse);
    });
  });

  group('buildCommandWithoutTests', () {
    test('is the plain build without a prebuild', () {
      writeScripts({'build': 'tsc', 'postbuild': 'node x.js'});
      expect(buildCommandWithoutTests(tmp)!.args, ['run', 'build']);
    });

    test('leaves out a prebuild that only tests, with pnpm', () {
      writeScripts({
        'build': 'tsc',
        'prebuild': 'pnpm test',
      }, lockFile: 'pnpm-lock.yaml');
      expect(buildCommandWithoutTests(tmp)!.args, [
        '--config.enable-pre-post-scripts=false',
        'run',
        'build',
      ]);
    });

    test('is null where the tests cannot be left out', () {
      writeScripts({'build': 'tsc', 'prebuild': 'node gen.js'});
      expect(buildCommandWithoutTests(tmp), isNull);
      writeScripts({
        'build': 'tsc',
        'prebuild': 'pnpm test',
        'postbuild': 'node x.js',
      });
      expect(buildCommandWithoutTests(tmp), isNull);
      // npm cannot leave out just the hooks of build.
      writeScripts({'build': 'tsc', 'prebuild': 'npm test'});
      expect(buildCommandWithoutTests(tmp), isNull);
    });
  });

  group('isPrivateNpmPackage', () {
    test('is true when private is the JSON boolean true', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"name":"foo","private":true}');
      expect(isPrivateNpmPackage(tmp), isTrue);
    });

    test('is false when private is false', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"name":"foo","private":false}');
      expect(isPrivateNpmPackage(tmp), isFalse);
    });

    test('is false when private is absent', () {
      File('${tmp.path}/package.json').writeAsStringSync('{"name":"foo"}');
      expect(isPrivateNpmPackage(tmp), isFalse);
    });

    test('is false when private is a non-boolean (e.g. the string "true")', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"name":"foo","private":"true"}');
      expect(isPrivateNpmPackage(tmp), isFalse);
    });

    test('is false when package.json is missing', () {
      expect(isPrivateNpmPackage(tmp), isFalse);
    });

    test('is false when package.json is not a JSON object', () {
      File('${tmp.path}/package.json').writeAsStringSync('[1,2,3]');
      expect(isPrivateNpmPackage(tmp), isFalse);
    });

    test('is false when package.json is malformed', () {
      File('${tmp.path}/package.json').writeAsStringSync('{ not json');
      expect(isPrivateNpmPackage(tmp), isFalse);
    });
  });

  // ###########################################################################
  group('readNpmDependencyNames(directory)', () {
    test('collects every dependency section', () {
      File('${tmp.path}/package.json').writeAsStringSync('''
{
  "name": "x",
  "dependencies": {"a": "^1.0.0"},
  "devDependencies": {"typescript": "~7.0.2"},
  "peerDependencies": {"b": "^2.0.0"},
  "optionalDependencies": {"c": "^3.0.0"}
}
''');
      expect(readNpmDependencyNames(tmp), {'a', 'typescript', 'b', 'c'});
    });

    test('is empty without a package.json', () {
      expect(readNpmDependencyNames(tmp), isEmpty);
    });

    test('is empty for an unparsable package.json', () {
      File('${tmp.path}/package.json').writeAsStringSync('{ "name": ');
      expect(readNpmDependencyNames(tmp), isEmpty);
    });

    test('is empty when package.json is not an object', () {
      File('${tmp.path}/package.json').writeAsStringSync('[1, 2]');
      expect(readNpmDependencyNames(tmp), isEmpty);
    });

    test('ignores a section that is not a map', () {
      File('${tmp.path}/package.json')
          .writeAsStringSync('{"name": "x", "dependencies": "nope"}');
      expect(readNpmDependencyNames(tmp), isEmpty);
    });
  });
}
