import hashlib
import json
import unittest
from unittest.mock import Mock, call, patch

from photo_worker import (FixtureApi, InvalidPhoto, TemporaryTransportFailure, WorkerError, cleanup_job, local_origin,
                          processing_job, run_batch, run_watched_batch)


PHOTO = "36a68aa3-04c7-42bc-a5da-893b0166d7a0"
ROOT = f"member-photo/{PHOTO}"
JOB = {"photo_id": PHOTO, "bucket": "profile-media", "input_path": f"{ROOT}/incoming.jpg",
       "normalized_path": f"{ROOT}/normalized.jpg"}


class WorkerTests(unittest.TestCase):
    @patch("photo_worker.time.sleep")
    def test_watch_retries_transient_queue_failure_but_denies_other_errors(self, sleep):
        api = Mock()
        api.jobs.side_effect = [TemporaryTransportFailure(), [], []]
        self.assertEqual(run_watched_batch(api, Mock(), 1, 1), (0, 0, 0, 0))
        sleep.assert_called_once_with(1)

        api.jobs.side_effect = WorkerError()
        sleep.reset_mock()
        with self.assertRaises(WorkerError):
            run_watched_batch(api, Mock(), 1, 1)
        sleep.assert_not_called()

    def test_refuse_non_loopback_and_out_of_scope_paths(self):
        self.assertEqual(local_origin("http://127.0.0.1:55437"), "http://127.0.0.1:55437")
        for origin in ("https://127.0.0.1:55437", "http://localhost:55437", "http://127.0.0.1:65536",
                       "http://127.0.0.1:55437/path", "http://127.0.0.1:55437@remote.test"):
            with self.assertRaises(WorkerError):
                local_origin(origin)
        for override in ({"bucket": "verification"}, {"input_path": f"{ROOT}/../incoming.jpg"},
                         {"normalized_path": "member-photo/3026cbc7-1468-423c-a448-acdfe68d5f03/normalized.jpg"}):
            with self.assertRaises(WorkerError):
                processing_job({**JOB, **override})
        with self.assertRaises(WorkerError):
            cleanup_job({"bucket": "profile-media", "path": "members/private.jpg"})

    def test_validated_derivative_is_written_before_checksum_registration(self):
        api = Mock()
        api.jobs.side_effect = [[JOB], [JOB["input_path"]]]
        api.get_photo.return_value = b"synthetic input"
        normalizer = Mock()
        normalizer.normalize.return_value = (20, 40, b"synthetic derivative")
        self.assertEqual(run_batch(api, normalizer, 1, 1), (1, 0, 0, 1))
        self.assertEqual(api.mock_calls, [
            call.jobs("sm_profile_photo_processing_jobs", 1, processing_job),
            call.get_photo(JOB["input_path"]),
            call.put_derivative(JOB["normalized_path"], b"synthetic derivative"),
            call.rpc("sm_register_validated_profile_photo", {"p_photo": PHOTO, "p_width": 20, "p_height": 40,
                      "p_sha256": hashlib.sha256(b"synthetic derivative").hexdigest()}),
            call.jobs("sm_profile_photo_cleanup_jobs", 1, cleanup_job),
            call.cleanup([JOB["input_path"]]),
        ])

    def test_reject_bad_bytes_without_writing_or_registering(self):
        api = Mock()
        api.jobs.side_effect = [[JOB], []]
        normalizer = Mock()
        normalizer.normalize.side_effect = InvalidPhoto()
        self.assertEqual(run_batch(api, normalizer, 1, 1), (0, 1, 0, 0))
        api.put_derivative.assert_not_called()
        api.rpc.assert_called_once_with("sm_reject_unprocessable_profile_photo", {"p_photo": PHOTO})

    def test_transient_write_error_never_attests_or_rejects(self):
        api = Mock()
        api.jobs.side_effect = [[JOB], []]
        api.put_derivative.side_effect = WorkerError()
        normalizer = Mock()
        normalizer.normalize.return_value = (20, 40, b"synthetic derivative")
        self.assertEqual(run_batch(api, normalizer, 1, 1), (0, 0, 1, 0))
        api.rpc.assert_not_called()

    def test_immutable_retry_compares_bytes_without_upsert(self):
        api = FixtureApi.__new__(FixtureApi)
        api.storage = "http://127.0.0.1:55437"
        api.request = Mock(return_value=(409, b""))
        api.get_photo = Mock(return_value=b"derivative")
        api.put_derivative(JOB["normalized_path"], b"derivative")
        self.assertEqual(api.request.call_args.kwargs["headers"]["x-upsert"], "false")
        api.get_photo.assert_called_once_with(JOB["normalized_path"])
        api.get_photo.return_value = b"other image"
        with self.assertRaises(WorkerError):
            api.put_derivative(JOB["normalized_path"], b"derivative")
        with self.assertRaises(WorkerError):
            api.put_derivative(JOB["input_path"], b"derivative")

    def test_cleanup_uses_explicit_paths_from_queue(self):
        api = FixtureApi.__new__(FixtureApi)
        api.storage = "http://127.0.0.1:55437"
        api.request = Mock(return_value=(200, b"[]"))
        api.cleanup([JOB["input_path"]])
        url, method, data, _ = api.request.call_args.args
        self.assertEqual(url, "http://127.0.0.1:55437/object/profile-media")
        self.assertEqual(method, "DELETE")
        self.assertEqual(json.loads(data), {"prefixes": [JOB["input_path"]]})


if __name__ == "__main__":
    unittest.main()
