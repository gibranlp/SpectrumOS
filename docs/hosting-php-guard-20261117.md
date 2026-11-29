# Hosting PHP execution restrictions — 2026-11-17

No remaining WordPress installation was found in the accessible account paths after the owner removed `hotelesencia.gibranlp.dev`. The cPanel domain inventory also no longer lists that site. Other applications use PHP without WordPress.

## Installed behavior

The web server rejects PHP-like request paths unless they name an existing script recorded in `repo/hosting/php-execution-policy.json`. The static parts of the websites therefore deny new PHP files, while current API and backend scripts remain eligible for execution. Existing access restrictions on configuration files and private endpoints are preserved. PHP includes inside approved applications are unaffected.

The rule covers `.php`, numbered PHP extensions, `.phtml`, `.pht`, `.phar`, and `.inc`, including mixed case, double extensions and path-info suffixes. New legitimate PHP entry points require an explicit policy update and redeployment. Existing applications have not been certified free of vulnerabilities by this change.

The guard is prepended to the site root and every existing nested `.htaccess` file. Apache child rewrite configurations can replace parent rules, so root-only deployment left three API checks unprotected; extending the guard into nested configurations resolved that verification failure. Future deployments must preserve the managed blocks, or rerun the guard after deploying reviewed source. Newly created nested rewrite configurations also need a guard.

This blocks HTTP access to unapproved scripts. It does not stop a compromised account from writing files or changing `.htaccess`, and it does not protect against malicious modifications to an approved script.

The rule uses Apache's [RewriteRule forbidden and end flags](https://httpd.apache.org/docs/2.4/rewrite/flags.html).

## Scope

| Domain | Existing PHP paths allowed by this guard |
| --- | ---: |
| gibranlp.dev | 13 |
| spectrum.gibranlp.dev | 1 |
| piday.gibranlp.dev | 0 |
| webapp.questlinecli.com | 1 |
| m.homepage.gibranlp.dev | 0 |
| ipgoc.gibranlp.dev | 0 |
| homepage.gibranlp.dev | 65 |
| questline.gibranlp.dev | 1 |
| oncosonrisas.org | 0 |
| grupolock.com | 0 |
| questlinecli.com | 3 |
| raizyaroma.com | 39 |
| helgen.gibranlp.dev | 1 |

The pre-existing deny rules remain authoritative for internal PHP files appearing in that count. The Igor commerce route uses a CGI front controller and is preserved.

## Verification

- Installed and read back 25 `.htaccess` files across 13 website folders.
- All 36 negative PHP requests across 12 publicly resolvable domains returned HTTP 403.
- All 21 other reachable recorded responses (pages, redirects, APIs, downloads, and commerce path) matched their baselines. Some baselines are authentication errors, redirects, or an existing 404; matching them is a routing regression check, not a full application test.
- Four real temporary files containing static text only were forbidden with HTTP 403 in the main site root, images, API, and Homepage uploads. All four were removed afterward.
- `helgen.gibranlp.dev` did not resolve before or after deployment; its folder configuration was installed and read back, but public behavior could not be verified. `ipgoc.gibranlp.dev` and `grupolock.com` already returned HTTP 403 on their homepages before this change.
- Local checks covered allowed-script matching, blocked extensions and path variants, static URLs, idempotence, backups, installation, and nested rewrite handling.
- No ISO was built and no desktop services were changed.

## Deployment and backups

The executable `scripts/spectrum-hosting-php-guard` accepts a policy path, defaults to the hosting account base directory, and previews changes unless `--apply` is provided. It must run on the hosting server; inspect the policy before deployment.

```
python3 spectrum-hosting-php-guard php-execution-policy.json
python3 spectrum-hosting-php-guard php-execution-policy.json --apply
```

Original site-root backups: `/home2/gibranlp/.php-guard-backups/20261117T133706Z`.

Final deployment backups (including nested configurations): `/home2/gibranlp/.php-guard-backups/20261117T133802Z`.

Each backup directory mirrors the website paths and records whether each `.htaccess` existed and its original permission mode. To undo the complete change, restore the original site-root backups and the original nested files from the final deployment backup; remove files recorded as previously absent. The final root backups already contain the initial managed guard.
