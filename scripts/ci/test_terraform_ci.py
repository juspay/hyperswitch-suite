"""Regression checks for provider policy and lock-file generation."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import terraform_ci as ci


class ProviderPolicyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.module = Path(self.temp.name)

    def write(self, text, name="main.tf"):
        (self.module / name).write_text(text)

    def test_exact_versions_and_aliases(self):
        self.write('''terraform { required_providers {
          aws = { source = "hashicorp/aws", version = "= 6.75.0", configuration_aliases = [aws.other] }
          random = { source = "hashicorp/random", version = "3.9.1" }
        } }
        resource "aws_s3_bucket" "test" { provider = aws.other }
        resource "random_id" "test" { byte_length = 4 }
        ''')
        self.assertEqual(ci.check_pins(self.module)["registry.terraform.io/hashicorp/aws"], "6.75.0")

    def test_rejects_ranges_missing_versions_and_interpolation(self):
        for version in ('~> 6.0', '>= 6.0', '= 6.75.0, < 7.0', '${var.version}', ''):
            with self.subTest(version=version):
                self.write('terraform { required_providers { aws = { source = "hashicorp/aws", version = '+json.dumps(version)+' } } }')
                with self.assertRaisesRegex(ValueError, 'exact version'):
                    ci.check_pins(self.module)

    def test_rejects_implicit_provider_despite_comment(self):
        self.write('# version = "= 6.75.0"\nresource "aws_s3_bucket" "test" {}')
        with self.assertRaisesRegex(ValueError, 'without an explicit'):
            ci.check_pins(self.module)

    def test_provider_configuration_also_needs_pin(self):
        self.write('provider "aws" { region = "us-east-1" }')
        with self.assertRaises(ValueError):
            ci.check_pins(self.module)

    def test_builtin_provider_needs_no_pin(self):
        self.write('resource "terraform_data" "test" { input = "test" }')
        self.assertEqual(ci.check_pins(self.module), {})

    def test_json_configuration(self):
        self.write(json.dumps({'terraform': {'required_providers': {'aws': {'source': 'hashicorp/aws', 'version': '= 6.75.0'}}}, 'resource': {'aws_s3_bucket': {'test': {}}}}), 'main.tf.json')
        self.assertEqual(len(ci.check_pins(self.module)), 1)

    def test_resolved_dependency_requires_root_pin(self):
        self.write('terraform { required_providers { aws = { version = "= 6.75.0" } } }')
        child = self.module / '.terraform/modules/child'
        child.mkdir(parents=True)
        (child / 'main.tf').write_text('resource "tls_private_key" "test" { algorithm = "RSA" }')
        (child.parent / 'modules.json').write_text(json.dumps({'Modules': [{'Key': 'child', 'Dir': '.terraform/modules/child'}]}))
        with self.assertRaisesRegex(ValueError, 'add an exact root pin'):
            ci.check_pins(self.module, resolved=True)
        with (self.module / 'main.tf').open('a') as stream:
            stream.write('\nterraform { required_providers { tls = { version = "= 4.4.2" } } }')
        self.assertEqual(len(ci.check_pins(self.module, resolved=True)), 2)

    def test_exact_pin_in_child_locks_shared_provider_selection(self):
        self.write('terraform { required_providers { aws = { version = "= 6.75.0" } } }')
        child = self.module / '.terraform/modules/child'
        child.mkdir(parents=True)
        (child / 'main.tf').write_text('terraform { required_providers { tls = { version = "= 4.4.2" } } }')
        (child.parent / 'modules.json').write_text(json.dumps({'Modules': [{'Key': 'child', 'Dir': '.terraform/modules/child'}]}))
        self.assertEqual(ci.check_pins(self.module, resolved=True)['registry.terraform.io/hashicorp/tls'], '4.4.2')

    def test_prune_keeps_trusted_hashes_for_unchanged_selection(self):
        lock = self.module / '.terraform.lock.hcl'
        lock.write_text('''# Maintained by Terraform.
provider "registry.terraform.io/hashicorp/aws" {
  version = "6.70.0"
  hashes = ["h1:old"]
}
provider "registry.terraform.io/hashicorp/tls" {
  version = "4.4.2"
  hashes = ["h1:keep"]
}
''')
        ci.prune_changed_selections(self.module, {'registry.terraform.io/hashicorp/aws': '6.75.0', 'registry.terraform.io/hashicorp/tls': '4.4.2'})
        self.assertNotIn('6.70.0', lock.read_text())
        self.assertIn('h1:keep', lock.read_text())
        self.assertIn('# Maintained', lock.read_text())

    def test_lockfile_only_change_selects_its_module(self):
        self.write('terraform {}')
        lock = self.module / '.terraform.lock.hcl'
        lock.write_text('# changed')
        relative = Path('terraform/aws/modules/example')
        with patch.object(ci, 'missing_lock_dirs', return_value=[]), patch.object(ci, 'run') as run, patch.object(Path, 'is_dir', return_value=True), patch.object(Path, 'is_file', return_value=True), patch.object(ci, 'tf_files', return_value=[relative / 'main.tf']):
            run.return_value.stdout = b'terraform/aws/modules/example/.terraform.lock.hcl\0'
            selection = ci.changes('base', 'head')
        self.assertEqual(selection['directories'], [str(relative)])
        self.assertEqual(selection['files'], [])

    def test_helper_change_rechecks_all_aws_modules(self):
        with patch.object(ci, 'run') as run, patch.object(ci, 'module_dirs', return_value=[ci.AWS / 'example']) as dirs, patch.object(Path, 'is_file', return_value=True):
            run.return_value.stdout = b'scripts/ci/terraform_ci.py\0'
            selection = ci.changes('base', 'head')
        dirs.assert_called_once_with(ci.AWS)
        self.assertEqual(selection['directories'], [str(ci.AWS / 'example')])

    def test_lock_coverage_rejects_missing_file(self):
        self.write('terraform { required_providers { aws = { version = "= 6.75.0" } } }')
        with patch.object(ci, 'module_dirs', return_value=[self.module]):
            with self.assertRaisesRegex(ValueError, 'missing provider lock file'):
                ci.check_locks()

    def test_lock_coverage_checks_version_and_hashes(self):
        self.write('terraform { required_providers { aws = { version = "= 6.75.0" } } }')
        lock = self.module / '.terraform.lock.hcl'
        for version, hashes, valid in [('6.70.0', '["h1:test"]', False), ('6.75.0', '[]', False), ('6.75.0', '["h1:test"]', True)]:
            lock.write_text('provider "registry.terraform.io/hashicorp/aws" { version = "'+version+'"\n hashes = '+hashes+'\n}')
            with patch.object(ci, 'module_dirs', return_value=[self.module]):
                if valid:
                    ci.check_locks()
                else:
                    with self.assertRaises(ValueError):
                        ci.check_locks()

    def test_lock_coverage_rejects_untracked_file(self):
        self.write('terraform {}')
        (self.module / '.terraform.lock.hcl').write_text('# lock')
        with patch.object(ci, 'module_dirs', return_value=[self.module]), patch.object(ci, 'missing_lock_dirs', return_value=[self.module]):
            with self.assertRaisesRegex(ValueError, 'not tracked by Git'):
                ci.check_locks(tracked=True)

    def test_missing_lock_selects_unchanged_module_for_generation(self):
        with patch.object(ci, 'run') as run, patch.object(ci, 'missing_lock_dirs', return_value=[ci.AWS / 'missing']):
            run.return_value.stdout = b'README.md\0'
            selection = ci.changes('base', 'head')
        self.assertEqual(selection['directories'], [str(ci.AWS / 'missing')])

    def test_documentation_uses_tracked_sources_and_excludes_downloads(self):
        with patch.object(ci, 'run') as run:
            run.return_value.stdout = (b'terraform/aws/modules/example/main.tf\0'
                                       b'terraform/aws/modules/example/variables.tf\0'
                                       b'terraform/aws/modules/example/.terraform/modules/remote/main.tf\0'
                                       b'terraform/aws/modules/nested/child/main.tf.json\0')
            directories = ci.documentation_dirs()
        self.assertEqual(directories, [Path('terraform/aws/modules/example'), Path('terraform/aws/modules/nested/child')])

    def test_provider_hashes_are_fetched_once_and_shared_without_losing_constraints(self):
        source = 'registry.terraform.io/hashicorp/aws'
        first, second = self.module / 'first', self.module / 'second'
        first.mkdir(); second.mkdir()
        (first / '.terraform.lock.hcl').write_text('provider "'+source+'" {\n version = "6.75.0"\n constraints = "6.75.0"\n hashes = ["h1:first", "zh:signed"]\n}\n')
        (second / '.terraform.lock.hcl').write_text('provider "'+source+'" {\n version = "6.75.0"\n constraints = ">= 6.0.0, 6.75.0"\n hashes = ["h1:second"]\n}\n')
        verified = {}
        with patch.object(ci, 'run') as run:
            ci.lock_providers(first, {source: '6.75.0'}, verified)
            ci.lock_providers(second, {source: '6.75.0'}, verified)
        run.assert_called_once()
        self.assertIn('-platform=darwin_arm64', run.call_args.args)
        self.assertIn(source, run.call_args.args)
        text = (second / '.terraform.lock.hcl').read_text()
        self.assertIn('h1:first', text)
        self.assertIn('h1:second', text)
        self.assertIn('zh:signed', text)
        self.assertIn('constraints = ">= 6.0.0, 6.75.0"', text)

    def test_provider_hash_cache_is_separate_for_each_version(self):
        source = 'registry.terraform.io/hashicorp/aws'
        verified = {}
        with patch.object(ci, 'run') as run:
            for version in ['6.74.0', '6.75.0']:
                (self.module / '.terraform.lock.hcl').write_text('provider "'+source+'" {\n version = "'+version+'"\n hashes = ["h1:test"]\n}\n')
                ci.lock_providers(self.module, {source: version}, verified)
        self.assertEqual(run.call_count, 2)

    def test_validation_does_not_use_upgrade_or_cloud_operations(self):
        self.write('terraform { required_providers { aws = { version = "= 6.75.0" } } }')
        with patch.object(ci, 'run') as run, patch.object(ci, 'AWS', self.module), patch.object(ci, 'lock_providers') as locking:
            ci.validate({'files': [], 'directories': [str(self.module)]})
        commands = [call.args for call in run.call_args_list]
        self.assertFalse(any('-upgrade' in command for command in commands))
        self.assertFalse(any('plan' in command or 'apply' in command for command in commands))
        self.assertTrue(any('-lockfile=readonly' in command for command in commands))
        locking.assert_called_once()


if __name__ == '__main__':
    unittest.main()
