# Account logout does not stop an in-flight login

account_logout clears the auth state but leaves the LaunchSubScript listener from account_authorize running. A later browser redirect runs finishLogin, which stores tokens and signs the account back in.

Options:
1. Login generation counter that logout increments; finishLogin discards older generations.
2. Stop the listener on logout.

Code-proven only; not run against PoB.
