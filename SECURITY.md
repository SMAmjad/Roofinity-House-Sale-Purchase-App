# Security

## Reporting a problem
Please use **Security → Report a vulnerability** on GitHub instead of opening a public issue.

## What protects the app
- Access to data is defined in [`firestore.rules`](firestore.rules). Deploy it to every Firebase project that uses this code.
- Bank details are injected at build time from `payment.json`, which is git-ignored.
- Firebase client keys identify the project. They are not secrets.

## Known limits
- The AI check runs on the phone, so a modified app could skip it. The admin still reviews every ad.
- Cloudinary uploads use an unsigned preset.
- The admin account is created on its first sign-in. Create it before sharing the app.
- Release builds are signed with the debug key.
