// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:io';

import 'package:gg_lang/gg_lang.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync();
  });

  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  group('detectTypeScriptPackageManager', () {
    test('returns pnpm when pnpm-lock.yaml exists', () {
      File('${tmp.path}/pnpm-lock.yaml').writeAsStringSync('');
      expect(
        detectTypeScriptPackageManager(tmp),
        TypeScriptPackageManager.pnpm,
      );
    });

    test('returns yarn when yarn.lock exists', () {
      File('${tmp.path}/yarn.lock').writeAsStringSync('');
      expect(
        detectTypeScriptPackageManager(tmp),
        TypeScriptPackageManager.yarn,
      );
    });

    test('pnpm wins over yarn when both lockfiles are present', () {
      File('${tmp.path}/pnpm-lock.yaml').writeAsStringSync('');
      File('${tmp.path}/yarn.lock').writeAsStringSync('');
      expect(
        detectTypeScriptPackageManager(tmp),
        TypeScriptPackageManager.pnpm,
      );
    });

    test('defaults to npm when no lockfile is present', () {
      expect(detectTypeScriptPackageManager(tmp), TypeScriptPackageManager.npm);
    });
  });

  group('TypeScriptPackageManager.execCommand', () {
    test('pnpm uses "pnpm exec <tool>"', () {
      final cmd = TypeScriptPackageManager.pnpm.execCommand('eslint', ['.']);
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['exec', 'eslint', '.']);
    });

    test('yarn uses "yarn <tool>"', () {
      final cmd = TypeScriptPackageManager.yarn.execCommand('tsc', [
        '--noEmit',
      ]);
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['tsc', '--noEmit']);
    });

    test('npm uses "npx <tool>"', () {
      final cmd = TypeScriptPackageManager.npm.execCommand('vitest', [
        'run',
        '--coverage',
      ]);
      expect(cmd.executable, 'npx');
      expect(cmd.args, ['vitest', 'run', '--coverage']);
    });
  });

  group('TypeScriptPackageManager.runCommand', () {
    test('pnpm uses "pnpm run <script>"', () {
      final cmd = TypeScriptPackageManager.pnpm.runCommand('test');
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['run', 'test']);
    });

    test('yarn uses "yarn run <script>"', () {
      final cmd = TypeScriptPackageManager.yarn.runCommand('lint');
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['run', 'lint']);
    });

    test('npm uses "npm run <script>"', () {
      final cmd = TypeScriptPackageManager.npm.runCommand('format:check');
      expect(cmd.executable, 'npm');
      expect(cmd.args, ['run', 'format:check']);
    });
  });

  group('TypeScriptPackageManager.runCommandWithoutHooks', () {
    test('pnpm switches its pre and post scripts off', () {
      final cmd = TypeScriptPackageManager.pnpm.runCommandWithoutHooks('build');
      expect(cmd!.executable, 'pnpm');
      expect(cmd.args, [
        '--config.enable-pre-post-scripts=false',
        'run',
        'build',
      ]);
    });

    test('npm runs the script with --ignore-scripts', () {
      final cmd = TypeScriptPackageManager.npm.runCommandWithoutHooks('build');
      expect(cmd!.executable, 'npm');
      expect(cmd.args, ['run', 'build', '--ignore-scripts']);
    });

    test('yarn cannot leave them out', () {
      expect(TypeScriptPackageManager.yarn.runCommandWithoutHooks('x'), null);
    });
  });

  group('TypeScriptPackageManager.publishCommand', () {
    test('pnpm publishes with --no-git-checks', () {
      final cmd = TypeScriptPackageManager.pnpm.publishCommand;
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['publish', '--no-git-checks']);
    });

    test('yarn uses "yarn publish"', () {
      final cmd = TypeScriptPackageManager.yarn.publishCommand;
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['publish']);
    });

    test('npm uses "npm publish"', () {
      final cmd = TypeScriptPackageManager.npm.publishCommand;
      expect(cmd.executable, 'npm');
      expect(cmd.args, ['publish']);
    });
  });

  group('TypeScriptPackageManager.updateCommand(latest)', () {
    test('pnpm upgrades with "pnpm update"', () {
      final cmd = TypeScriptPackageManager.pnpm.updateCommand(latest: false);
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['update']);
    });

    test('pnpm crosses majors with --latest', () {
      final cmd = TypeScriptPackageManager.pnpm.updateCommand(latest: true);
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['update', '--latest']);
    });

    test('yarn upgrades with "yarn upgrade"', () {
      final cmd = TypeScriptPackageManager.yarn.updateCommand(latest: false);
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['upgrade']);
    });

    test('yarn crosses majors with --latest', () {
      final cmd = TypeScriptPackageManager.yarn.updateCommand(latest: true);
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['upgrade', '--latest']);
    });

    for (final latest in [true, false]) {
      test('npm uses "npm update" with latest = $latest', () {
        // npm has no cross-major update, so the flag makes no difference.
        final cmd = TypeScriptPackageManager.npm.updateCommand(latest: latest);
        expect(cmd.executable, 'npm');
        expect(cmd.args, ['update']);
      });
    }
  });

  group('TypeScriptPackageManager.pinCommand(package, version)', () {
    test('pnpm pins without --latest', () {
      // pnpm refuses --latest together with an explicit spec
      // (ERR_PNPM_LATEST_WITH_SPEC); without it the update moves the package
      // into the named line in either direction.
      final cmd = TypeScriptPackageManager.pnpm.pinCommand(
        package: 'typescript',
        version: '6',
      );
      expect(cmd.executable, 'pnpm');
      expect(cmd.args, ['update', '--save-exact', 'typescript@6']);
    });

    test('yarn pins with --exact', () {
      final cmd = TypeScriptPackageManager.yarn.pinCommand(
        package: 'typescript',
        version: '6',
      );
      expect(cmd.executable, 'yarn');
      expect(cmd.args, ['upgrade', '--exact', 'typescript@6']);
    });

    test('npm pins with --save-exact', () {
      final cmd = TypeScriptPackageManager.npm.pinCommand(
        package: 'typescript',
        version: '6',
      );
      expect(cmd.executable, 'npm');
      expect(cmd.args, ['install', '--save-exact', 'typescript@6']);
    });
  });

  group('TypeScriptPackageManager.lockFile', () {
    test('maps each package manager to its lock file', () {
      expect(TypeScriptPackageManager.pnpm.lockFile, 'pnpm-lock.yaml');
      expect(TypeScriptPackageManager.yarn.lockFile, 'yarn.lock');
      expect(TypeScriptPackageManager.npm.lockFile, 'package-lock.json');
    });
  });

  group('lockFileFor', () {
    test('returns pubspec.lock for Dart/Flutter projects', () {
      File('${tmp.path}/pubspec.yaml').writeAsStringSync('name: x\n');
      expect(lockFileFor(tmp), 'pubspec.lock');
    });

    test('returns the package-manager lock file for TypeScript projects', () {
      File('${tmp.path}/package.json').writeAsStringSync('{"name":"x"}');
      File('${tmp.path}/tsconfig.json').writeAsStringSync('{}');
      expect(lockFileFor(tmp), 'package-lock.json');

      File('${tmp.path}/pnpm-lock.yaml').writeAsStringSync('');
      expect(lockFileFor(tmp), 'pnpm-lock.yaml');
    });

    test('throws for a project without a manifest', () {
      expect(
        () => lockFileFor(tmp),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('no lock file'),
          ),
        ),
      );
    });
  });

  group('allLockFileNames', () {
    test('contains the lock files of all languages and package managers', () {
      expect(allLockFileNames, {
        'pubspec.lock',
        'pnpm-lock.yaml',
        'yarn.lock',
        'package-lock.json',
      });
    });
  });
}
