"""Synthetic feeds and mocked network. These tests never need a subscription."""
import base64
import contextlib
import io
import unittest
from unittest.mock import patch

from mac import duality_validate as check


class ReaderTests(unittest.TestCase):
    def test_subscription_request(self):
        with patch.object(check, 'public_host', return_value=True), \
                patch.object(check.http.client, 'HTTPSConnection') as https:
            result = https.return_value.getresponse.return_value
            result.status, result.read.return_value = 200, b'mock'
            self.assertEqual(check.fetch('https://example.invalid/v1/sub/secret?x=y'), b'mock')
            https.return_value.request.assert_called_once_with(
                'GET', '/v1/sub/secret?format=links',
                headers={'User-Agent': 'duality-router/1.0.0 (OpenWrt)'})
            result.status = 302
            with self.assertRaises(ValueError):
                check.fetch('https://example.invalid/v1/sub/secret')
            self.assertEqual(https.call_count, 2)

    def test_reject_invalid_source_before_request(self):
        with patch.object(check.http.client, 'HTTPSConnection') as https:
            for url in ['http://example.invalid/v1/sub/x', 'https://example.invalid/v1/sub/',
                        'https://example.invalid/login', 'https://127.0.0.1/v1/sub/x',
                        'https://a:b@example.invalid/v1/sub/x', 'https://example.invalid/v1/sub/x\nother']:
                with self.assertRaises(ValueError):
                    check.fetch(url)
            https.assert_not_called()

    def test_raw_and_wrapped_base64(self):
        raw = b'trojan://private\r\nss://other\r\nunsupported://hidden\n'
        encoded = base64.b64encode(raw)
        for data in [raw, encoded[:8] + b'\r\n' + encoded[8:]]:
            self.assertEqual(check.profiles(data), (['trojan://private', 'ss://other'], 1))

    def test_empty_and_invalid(self):
        for data in [b'', b'login first', b'unsupported://only', b'??', b'ss://']:
            with self.assertRaises(ValueError):
                check.profiles(data)

    def test_failure_and_labels_are_private(self):
        log = io.StringIO()
        with contextlib.redirect_stdout(log), patch.object(check, 'decode', side_effect=[
                ValueError('private'), {'type': 'vless', 'tag': 'private', 'server': 'private',
                                        'transport': {'type': 'private'}}]), \
                patch.object(check, 'config_ok', return_value=True):
            self.assertFalse(check.validate(['private', 'private'], live=False))
        self.assertNotIn('private', log.getvalue())
        self.assertIn('decode=failed', log.getvalue())
        self.assertIn('config=ok', log.getvalue())

    def test_no_traffic_for_rejected_configs(self):
        with patch.object(check, 'decode', return_value={'type': 'trojan'}), \
                patch.object(check, 'config_ok', return_value=False), \
                patch.object(check, 'probe') as probe, contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(check.validate(['private'], live=True))
            probe.assert_not_called()

    def test_no_false_pass(self):
        self.assertEqual(check.compare_exit(None, None), 'unknown')
        self.assertEqual(check.compare_exit('a', 'a'), 'same')
        self.assertEqual(check.compare_exit('a', 'b'), 'changed')
        self.assertEqual(check.compare_exit(None, 'b'), 'unknown')

    def test_public_addresses_only(self):
        for address in ['127.0.0.1', '::1', '192.0.2.1', '10.77.0.1']:
            self.assertFalse(check.public_host(address))

    def test_only_complete_live_check_passes(self):
        private = 'private.invalid'
        ob = {'type': 'vless', 'tag': private, 'server': private, 'uuid': private}
        for traffic, expected in [((True, 'different'), True), ((False, 'different'), False),
                                  ((True, 'direct'), False), ((True, None), False)]:
            log = io.StringIO()
            with patch.object(check, 'decode', return_value=dict(ob)), \
                    patch.object(check, 'public_host', return_value=True), \
                    patch.object(check, 'config_ok', return_value=True), \
                    patch.object(check, 'probe', return_value=traffic), \
                    contextlib.redirect_stdout(log):
                self.assertEqual(check.validate(['secret'], True, 'direct'), expected)
            for value in [private, 'direct', 'different', 'secret']:
                self.assertNotIn(value, log.getvalue())

    def test_refuse_insecure_tls(self):
        ob = {'type': 'vless', 'server': 'private', 'tls': {'insecure': True}}
        with patch.object(check, 'decode', return_value=ob), \
                patch.object(check, 'config_ok', return_value=True), \
                patch.object(check, 'probe') as probe, contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(check.validate(['private'], True, 'direct'))
            probe.assert_not_called()
