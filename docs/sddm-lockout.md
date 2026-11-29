# SDDM account lockout feedback

The SpectrumOS theme shows the selected account's real PAM lockout status. On a
standard Arch configuration, three failed attempts within fifteen minutes lock
the account for ten minutes. The observer reads the effective SDDM PAM stack and
`faillock.conf`; it does not change the threshold, timeout, PAM stack, or counters.

While the account is locked, the theme shows a countdown and disables password
submission. Selecting another account remains available. Permanent locks show
administrator guidance instead of a countdown. Restart guidance appears only
when the actual failure-record directory is on a temporary filesystem; persistent
lock records do not offer this guidance. “Restart” does not mean a factory reset.

`/usr/lib/spectrumos/sddm-lockout-status` runs as the system service
`spectrumos-login-lockout.service`. It invokes `faillock` only for read operations
and publishes a minimal status file at `/run/spectrumos-login/lockouts.json`.
Remote addresses and failure-source text are never published. The file is
root-owned and readable by the greeter; the observer cannot reset a lockout. It
refreshes when records or policy files change and emits a heartbeat every ten
seconds. The greeter rejects status older than thirty seconds and falls back to
ordinary authentication/PAM messages when status is unavailable.

The countdown matches PAM's valid-record interval and unlock boundary rather
than guessing from the number of failures observed by this greeter. It therefore
survives greeter reloads and reflects failures from other PAM services too.
Custom or inconsistent authentication stacks fall back without fabricating a
countdown. PAM continues enforcing authentication independently of the theme.

The package and manual installer enable the observer. Deploy theme files without
restarting SDDM during an active desktop session: restarting the display manager
would terminate that session. Validate with isolated fixtures and the SDDM test
preview; never deliberately lock the user's real account as a test.
