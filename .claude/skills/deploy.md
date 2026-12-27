---
description: Build, install and verify Anvil on the iPhone from a Mac
user-invocable: true
---

# Deploy to Device

Run on a Mac, from the project root:

1. `xtool dev build` and fix any errors.
2. `scripts/install-phone.sh` with the variables it lists. Use the bundle id already installed on the phone so its data stays.
3. Take a screenshot of the phone before launching, and leave it alone if someone is using it.
4. Report the installed version.
