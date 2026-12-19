# Privacy notice template

A starting point for the privacy notice of a Gravas instance. Replace the
parts in [brackets], remove what does not apply and have it checked by
someone who knows the law that applies to you. **This is not legal advice.**

---

## Privacy notice for [instance name] ([https://gravas.example.org])

[Operator name, address, contact email] runs this Gravas instance
("we"). Gravas helps [project/organization] decide which issues to work on
first by asking people to compare two issues at a time.

### What we process, and why

| Data | Purpose | Legal basis (GDPR) |
| --- | --- | --- |
| Your forge account: numeric ID, login, display name, avatar URL, account creation date | Logging you in, showing who you are, voter rules such as a minimum account age | Art. 6(1)(b) (providing the service you use) |
| Access tokens from GitHub/GitLab (stored encrypted) | Reading your permissions on the project's repositories; for repository admins, reading issues and writing labels/fields | Art. 6(1)(b) |
| Your role on the project's repositories (e.g. "write") | Weighting votes and voter rules set by the project | Art. 6(1)(f) (the project's interest in weighting votes) |
| Your votes and skipped pairs, with time stamps | Computing the rankings | Art. 6(1)(b) |
| IP address in the audit log of security-relevant actions (login, admin changes) | Security, abuse prevention | Art. 6(1)(f); kept for [90] days |
| A session cookie | Keeping you logged in; no tracking or analytics cookies are used | Art. 6(1)(b); technically necessary |

Issues shown in Gravas come from the project's repositories on [GitHub /
GitLab]. Gravas does not use analytics, advertising or tracking.

### Who sees your data

- **Project admins** see who voted on their project's boards, how many votes
  each person cast, their activity (votes per day and hour) and their role,
  and can void a person's votes.
- **Instance admins** ([names or role]) see the user list and the audit log.
- Rankings show issues and scores, never who voted how.

Data is stored on servers of [hosting provider, country]. When you log in or
a repository syncs, Gravas talks to [GitHub (GitHub, Inc., USA) /
gitlab.example.org]; their privacy policies apply there.

### How long we keep it

- Your account data until you delete your account.
- IP addresses in the audit log for [90] days.
- After you delete your account, see below.

### Deleting your account

You can delete your account yourself on the **Account** page. Gravas then
deletes your name, avatar, linked forge accounts with their tokens, your
skipped pairs and your admin roles, and removes your login names and IP
addresses from the audit log.

Your **votes stay** in the rankings, anonymously, because removing them
would change decisions others have built on. So that nobody can vote twice
by deleting their account and signing up again, Gravas keeps a keyed hash
(HMAC-SHA256) of each forge account ID. It cannot be turned back into the
account ID; it can only recognize the same forge account if it logs in
again, in which case your new votes replace the old anonymous ones. This is
pseudonymization based on our legitimate interest in fair votes
(Art. 6(1)(f)). We keep the hash [for as long as the instance exists /
for N days].

### Your rights

You have the right to access, rectify, erase and restrict the processing of
your data, to data portability and to object to processing based on
legitimate interests. Contact [email]. You can also lodge a complaint with a
data protection authority, e.g. [authority].
