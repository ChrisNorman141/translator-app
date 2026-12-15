CREATE TABLE gateway.push_device (
    endpoint text PRIMARY KEY,
    platform text NOT NULL CHECK (platform IN ('fcm', 'wns')),
    owner_id text NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON gateway.push_device TO gateway_app;
