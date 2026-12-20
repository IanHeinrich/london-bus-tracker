# bustracker_server

The Serverpod server for London Bus Tracker: endpoints, `.spy.yaml` models and
migrations, grouped by feature under `lib/src/features/`.

The databases come from Docker, because the embedded PostgreSQL is broken in
this Serverpod beta. Both bind to loopback only: `postgres` on 8190 for
development and `postgres_test` on 9190 for tests. Run everything from this
directory.

Start the server:

    docker compose up -d postgres
    serverpod start

When you are finished, you can shut down the running server with `Q`.

Run the tests:

    docker compose up -d postgres_test
    dart test
