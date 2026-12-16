"""Test two-session behaviour on the disposable native PostgreSQL fixture."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from queue import Queue
from threading import Barrier
from time import monotonic, sleep
from uuid import UUID

import psycopg


VIEWER = UUID("00000000-0000-4000-8000-000000000041")
CANDIDATE = UUID("00000000-0000-4000-8000-000000000042")
VIEWER_PROFILE = UUID("00000000-0000-4000-8000-000000000051")
CANDIDATE_PROFILE = UUID("00000000-0000-4000-8000-000000000052")
INTEREST_KEY = UUID("00000000-0000-4000-8000-000000000061")
MESSAGE_KEY = UUID("00000000-0000-4000-8000-000000000062")


def connect(port, *, autocommit=False):
    return psycopg.connect(
        host="127.0.0.1",
        hostaddr="127.0.0.1",
        port=port,
        dbname="shubhmangal_m02_test",
        user="postgres",
        connect_timeout=3,
        sslmode="disable",
        gssencmode="disable",
        autocommit=autocommit,
    )


def as_member(conn, account_id):
    conn.execute("SET LOCAL lock_timeout = '10s'")
    conn.execute("SET LOCAL statement_timeout = '15s'")
    conn.execute("SELECT set_config('request.jwt.claim.sub', %s, true)", (str(account_id),))
    conn.execute("SET LOCAL ROLE authenticated")


def seed(port):
    with connect(port) as conn:
        allowed, = conn.execute(
            """
            SELECT current_database() = 'shubhmangal_m02_test'
               AND inet_server_addr() = '127.0.0.1'::inet
               AND NOT EXISTS (SELECT 1 FROM auth.users)
            """
        ).fetchone()
        if not allowed:
            raise RuntimeError("Expected an empty disposable loopback fixture")

        for account_id, profile_id, label in (
            (VIEWER, VIEWER_PROFILE, "viewer"),
            (CANDIDATE, CANDIDATE_PROFILE, "candidate"),
        ):
            conn.execute(
                """
                INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
                VALUES (%s, 'authenticated', 'authenticated', %s, now())
                """,
                (account_id, f"m02-{label}@example.invalid"),
            )
            conn.execute(
                """
                INSERT INTO matrimony.matrimonial_profiles
                    (id, subject_account_id, display_name, date_of_birth, community_id, status, published_at)
                VALUES (%s, %s, %s, (current_date - interval '30 years')::date,
                    (SELECT id FROM catalog.communities WHERE code = 'lingayat'), 'active', now())
                """,
                (profile_id, account_id, label),
            )
            conn.execute(
                "INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable) VALUES (%s, true)",
                (profile_id,),
            )


def send_interest(port, start):
    with connect(port) as conn:
        as_member(conn, VIEWER)
        start.wait(timeout=5)
        interest_id, = conn.execute(
            "SELECT public.sm_send_interest(%s, %s, %s)",
            (VIEWER_PROFILE, CANDIDATE_PROFILE, INTEREST_KEY),
        ).fetchone()
        return interest_id


def accept_interest(port, interest_id, start):
    try:
        with connect(port) as conn:
            as_member(conn, CANDIDATE)
            start.wait(timeout=5)
            conversation_id, = conn.execute(
                "SELECT public.sm_respond_interest(%s, %s, true)", (CANDIDATE_PROFILE, interest_id)
            ).fetchone()
            return conversation_id
    except psycopg.errors.RaiseException as exc:
        if exc.diag.message_primary != "Interest unavailable":
            raise
        return None


def send_while_blocking(port, conversation_id, ready):
    try:
        with connect(port) as conn:
            as_member(conn, CANDIDATE)
            ready.put(conn.info.backend_pid)
            conn.execute(
                "SELECT public.sm_send_message(%s, %s, %s, %s)",
                (CANDIDATE_PROFILE, conversation_id, MESSAGE_KEY, "Synthetic concurrent message"),
            )
    except psycopg.errors.InsufficientPrivilege:
        return
    raise AssertionError("Message creation was allowed after the block committed")


def wait_for_pair_lock(port, sender_pid, blocking_pid):
    with connect(port, autocommit=True) as observer:
        deadline = monotonic() + 5
        while monotonic() < deadline:
            waiting, = observer.execute(
                "SELECT %s = ANY(pg_blocking_pids(%s))", (blocking_pid, sender_pid)
            ).fetchone()
            if waiting:
                return
            sleep(0.05)
    raise AssertionError("Expected concurrent sender to wait for the blocking transaction")


def verify_interactions(port):
    start = Barrier(2)
    with ThreadPoolExecutor(max_workers=2) as threads:
        first = threads.submit(send_interest, port, start)
        second = threads.submit(send_interest, port, start)
        interest_id = first.result(timeout=20)
        if interest_id is None or second.result(timeout=20) != interest_id:
            raise AssertionError("Concurrent retries did not return one interest")

    with connect(port) as conn:
        count, = conn.execute(
            "SELECT count(*) FROM matching.interests WHERE sender_profile_id = %s",
            (VIEWER_PROFILE,),
        ).fetchone()
        if count != 1:
            raise AssertionError("Concurrent retries wrote more than one interest")

    start = Barrier(2)
    with ThreadPoolExecutor(max_workers=2) as threads:
        pending = [threads.submit(accept_interest, port, interest_id, start) for _ in range(2)]
        created = [f.result(timeout=20) for f in pending]
    if created.count(None) != 1:
        raise AssertionError("Concurrent acceptance did not create exactly one conversation")
    conversation_id = next(result for result in created if result is not None)

    ready = Queue()
    with ThreadPoolExecutor(max_workers=1) as threads:
        with connect(port) as blocker:
            as_member(blocker, VIEWER)
            blocker.execute("SELECT public.sm_block_profile(%s, %s)", (VIEWER_PROFILE, CANDIDATE_PROFILE))
            sender = threads.submit(send_while_blocking, port, conversation_id, ready)
            wait_for_pair_lock(port, ready.get(timeout=5), blocker.info.backend_pid)
        sender.result(timeout=15)

    with connect(port) as conn:
        count, = conn.execute(
            "SELECT count(*) FROM messaging.messages WHERE conversation_id = %s", (conversation_id,)
        ).fetchone()
        if count != 0:
            raise AssertionError("A message was persisted across the block")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("port", type=int, help="Port of the disposable loopback PostgreSQL fixture")
    port = parser.parse_args().port
    seed(port)
    try:
        verify_interactions(port)
    finally:
        with connect(port) as conn:
            conn.execute("DELETE FROM matrimony.matrimonial_profiles WHERE id = ANY(%s)", ([VIEWER_PROFILE, CANDIDATE_PROFILE],))
            conn.execute("DELETE FROM auth.users WHERE id = ANY(%s)", ([VIEWER, CANDIDATE],))
    print("Concurrent interest retries, single-winner acceptance and block-versus-send checks passed.")


if __name__ == "__main__":
    main()
