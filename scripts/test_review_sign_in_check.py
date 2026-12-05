"""Offline cases for review-sign-in-check.py: each outcome App Review could meet."""

import importlib.util
import os
import pathlib
import unittest
from unittest import mock

# The failures below are expected: printed as GitHub annotations they read as the real check failing.
os.environ.pop("GITHUB_ACTIONS", None)

spec = importlib.util.spec_from_file_location("check", pathlib.Path(__file__).with_name("review-sign-in-check.py"))
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)

SIGN_IN = {"response": {"id": "sia_1", "supported_first_factors": [{"strategy": "email_code"}, {"strategy": "password"}]}}


def attempt(status):
    return {
        "response": {"status": status, "created_session_id": "sess_1"},
        "client": {"sessions": [{"id": "sess_1", "last_active_token": {"jwt": "jwt_1"}}]},
    }


class ReviewAccountTests(unittest.TestCase):
    def test_versions_are_filtered_by_a_name_app_store_connect_accepts(self):
        # « appStoreVersionState » answered 400 on 2026-12-05; « appVersionState » is the filter.
        urls = []
        def answer(method, url, headers, body=None):
            urls.append(url)
            return (200, {}, {"data": []})
        with mock.patch.object(check, "http", side_effect=answer), mock.patch.object(check, "asc_token", return_value="t"):
            with self.assertRaises(SystemExit) as stop:
                check.review_account()
        self.assertEqual(stop.exception.code, 0)
        self.assertIn("filter%5BappVersionState%5D", urls[0])


class SignInTests(unittest.TestCase):
    def run_sign_in(self, second):
        answers = iter([(200, {"Authorization": "client_1"}, SIGN_IN), second])
        with mock.patch.object(check, "http", side_effect=lambda *a, **k: next(answers)) as http:
            return check.sign_in("e", "p"), http

    def test_a_password_alone_gets_in(self):
        token, http = self.run_sign_in((200, {}, attempt("complete")))
        self.assertEqual(token, "jwt_1")
        # The client token Clerk handed back rides on the password step, as the SDK sends it.
        self.assertEqual(http.call_args_list[1].args[2]["Authorization"], "client_1")

    def test_device_trust_fails_the_check(self):
        with self.assertRaises(SystemExit):
            self.run_sign_in((200, {}, attempt("needs_client_trust")))

    def test_a_wrong_password_fails_the_check(self):
        with self.assertRaises(SystemExit):
            self.run_sign_in((422, {}, {"errors": [{"code": "form_password_incorrect"}]}))

    def test_an_account_not_onboarded_fails_the_check(self):
        with mock.patch.object(check, "http", return_value=(200, {}, {"profile": {"onboardingCompletedAt": None}})):
            with self.assertRaises(SystemExit):
                check.check_profile("jwt_1")

    def test_an_onboarded_account_passes(self):
        with mock.patch.object(check, "http", return_value=(200, {}, {"profile": {"onboardingCompletedAt": "2026-11-24T10:00:00Z"}})):
            check.check_profile("jwt_1")


if __name__ == "__main__":
    unittest.main()
