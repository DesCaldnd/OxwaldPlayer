import base64
import io
import ipaddress
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tool import publish_pass_release as release


class ReleaseTest(unittest.TestCase):
    def test_asset_is_bound_to_commit_and_sha256(self):
        tag = "v1.2.3"
        source = "e" * 40
        digest = "f" * 64
        canonical = f"https://github.com/{release.REPOSITORY}/releases/download/{tag}/{release.APK}"
        asset = {"name": release.APK, "digest": f"sha256:{digest}", "browser_download_url": canonical}
        github_release = {"draft": False, "prerelease": False, "assets": [asset]}

        def mock_gh(sha=source):
            return patch.object(
                release.subprocess, "check_output",
                side_effect=[json.dumps({"sha": sha}), json.dumps(github_release)],
            )

        with mock_gh():
            self.assertEqual(release.verify_asset(tag, source, digest), canonical)
        with mock_gh(sha="0" * 40), self.assertRaisesRegex(ValueError, "reviewed Android artifact"):
            release.verify_asset(tag, source, digest)
        with mock_gh(), self.assertRaisesRegex(ValueError, "reviewed Android artifact"):
            release.verify_asset(tag, source, "0" * 64)
        asset["browser_download_url"] = "https://example.com/app.apk"
        with mock_gh(), self.assertRaisesRegex(ValueError, "reviewed Android artifact"):
            release.verify_asset(tag, source, digest)

    def test_signing_covers_raw_sha256_and_not_its_hex_representation(self):
        raw = hashlib.sha256(b"test Android artifact").digest()
        key = subprocess.check_output(["openssl", "genpkey", "-algorithm", "ED25519"])
        signature = base64.b64decode(release.sign_digest(raw.hex(), key.decode("ascii")), validate=True)
        self.assertEqual(len(signature), 64)

        with tempfile.TemporaryDirectory() as directory:
            tmp = Path(directory)
            public_key = subprocess.check_output(["openssl", "pkey", "-pubout"], input=key)
            (tmp / "public.pem").write_bytes(public_key)
            (tmp / "signature.bin").write_bytes(signature)
            payload = tmp / "payload.bin"
            command = [
                "openssl", "pkeyutl", "-verify", "-rawin", "-pubin",
                "-inkey", str(tmp / "public.pem"), "-sigfile", str(tmp / "signature.bin"), "-in", str(payload),
            ]
            payload.write_bytes(raw)
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)
            payload.write_text(raw.hex(), encoding="ascii")
            self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)

    def test_signing_key_must_match_embedded_public_key(self):
        key = subprocess.check_output(["openssl", "genpkey", "-algorithm", "ED25519"])
        public_der = subprocess.check_output(["openssl", "pkey", "-pubout", "-outform", "DER"], input=key)
        public = public_der[-32:]
        expected = base64.b64encode(public).decode("ascii")
        release.check_signing_key(key.decode("ascii"), expected)

        mismatch = base64.b64encode(bytes([public[0] ^ 1]) + public[1:]).decode("ascii")
        with self.assertRaisesRegex(ValueError, "does not match the embedded Ed25519 public key"):
            release.check_signing_key(key.decode("ascii"), mismatch)
        with self.assertRaisesRegex(ValueError, "Invalid Ed25519 release signing PEM") as error:
            release.check_signing_key("private key contents must not be logged", expected)
        self.assertNotIn("key contents", str(error.exception))

    def test_no_oidc_token_sent_to_non_github_url(self):
        with patch.dict(release.os.environ, {"ACTIONS_ID_TOKEN_REQUEST_URL": "https://example.com/token"}):
            with patch.object(release, "request_json") as request:
                with self.assertRaisesRegex(ValueError, "token request URL"):
                    release.oidc_token()
                request.assert_not_called()


    def test_pass_dns_only_supplies_verified_public_ipv4(self):
        for raw in ("1.1.1.1", "127.0.0.1", "10.20.30.40", "224.0.0.1", "not-ip", 16843009):
            record = {"Status": 0, "Answer": [{"type": 1, "name": "oxwald.ru.", "data": raw}]}
            with self.subTest(raw=raw), patch.object(release, "build_opener") as opener:
                opener.return_value.open.return_value = io.BytesIO(json.dumps(record).encode())
                if raw == "1.1.1.1":
                    self.assertEqual(release.public_pass_ipv4(), ipaddress.IPv4Address(raw))
                else:
                    with self.assertRaises(ValueError):
                        release.public_pass_ipv4()
                opener.return_value.open.assert_called_once_with(release.PASS_PUBLIC_DNS, timeout=12)

    def test_pass_token_is_sent_only_to_original_https_host_through_stdin(self):
        token = "header.payload.signature"
        result = subprocess.CompletedProcess([], 0, "204", "")
        endpoint = f"{release.PASS_RELEASE}/verify"
        with patch.object(release.subprocess, "run", return_value=result) as curl:
            status = release.pass_status(endpoint, "1.1.1.1", token, "{}")
            self.assertEqual(status, 204)
            argv = curl.call_args.args[0]
            self.assertIn("oxwald.ru:443:1.1.1.1", argv)
            self.assertEqual(argv[-1], endpoint)
            self.assertNotIn(token, " ".join(argv))
            self.assertNotIn("--location", argv)
            self.assertNotIn("--insecure", argv)
            self.assertEqual(curl.call_args.kwargs["input"], f"Authorization: Bearer {token}\n")
            with self.assertRaises(ValueError):
                release.pass_status("https://example.com", "1.1.1.1", token, "{}")
            with self.assertRaises(ValueError):
                release.pass_status(endpoint, "127.0.0.1", token, "{}")
            curl.assert_called_once()

    def test_pass_probe_retries_transient_status_with_fresh_oidc_token(self):
        with patch.object(release, "public_pass_ipv4", return_value=ipaddress.IPv4Address("1.1.1.1")), patch.object(
            release, "oidc_token", side_effect=["first.token.sig", "next.token.sig"],
        ) as tokens, patch.object(release, "pass_status", side_effect=[503, 204]) as request, patch.object(
            release.time, "sleep",
        ):
            release.register_with_pass({"sourceSha": "123"}, probe=True)
            self.assertEqual(tokens.call_count, 2)
            self.assertEqual([attempt.args[2] for attempt in request.call_args_list], ["first.token.sig", "next.token.sig"])


if __name__ == "__main__":
    unittest.main()
