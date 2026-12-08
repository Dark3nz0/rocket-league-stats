-- Where the API call came from (client address, forwarded address, user agent), for the audit trail.
ALTER TABLE audit_log ADD COLUMN changed_from VARCHAR(300);
