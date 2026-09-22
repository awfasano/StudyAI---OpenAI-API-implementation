# Domain and search setup — September 21, 2026

## Working public site

https://awfasano.github.io/aicademy-pages/

Five public pages are listed in https://awfasano.github.io/aicademy-pages/sitemap.xml. The origin-level https://awfasano.github.io/robots.txt advertises this sitemap. Canonicals, social URLs, and SoftwareApplication structured data use the working GitHub URL. The project retains Google's ownership-verification meta tag.

Search Console property: `https://awfasano.github.io/aicademy-pages/`. Ownership verified using the existing owner's signed-in Google account. See PUBLISHING_STATUS.md for sitemap processing and indexing results. Verification/submission does not establish indexing or rankings.

## Custom domain still pending

Public observations:

- `theaistudytool.com` serves a separate “Hello World” page.
- Nameservers: `leia.ns.cloudflare.com`, `ishaan.ns.cloudflare.com`.
- Apex public A response: `172.64.80.1`. Account-side records and proxy/Worker configuration are unknown.
- `www.theaistudytool.com` returned no CNAME in the public check; this alone does not establish its account configuration.
- AIcademy GitHub Pages custom domain is currently null.
- Both available Chrome profiles showed Cloudflare's sign-in page. No DNS or domain setting was changed. A login handoff is open in the Paintu3D Chrome profile.

After the owner signs in and confirms connecting this domain:

1. Inspect the exact Cloudflare zone, existing web records and Worker routes. Preserve unrelated records, including mail and verification records. Capture the prior web-record values for rollback.
2. Verify domain ownership for GitHub Pages, then configure `theaistudytool.com` in `awfasano/aicademy-pages` before pointing DNS there. Keep the verification TXT record.
3. For direct GitHub Pages hosting, GitHub documents apex A records `185.199.108.153`, `185.199.109.153`, `185.199.110.153`, and `185.199.111.153`; `www` CNAME goes to `awfasano.github.io` (without a project path). Reconcile these with the actual zone; do not blindly append records to a conflicting configuration. DNS-only records simplify GitHub's certificate validation.
4. Verify apex/www behavior, HTTPS certificate issuance and redirect behavior before changing advertised URLs. Preserve working access throughout the transition where possible.
5. Update canonical, Open Graph, structured-data, robots and sitemap URLs together. Publish and verify all pages. Add the domain's Search Console property and submit its sitemap. Update prior GitHub sitemap discovery to reflect the migration.

References: [GitHub custom-domain setup](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site), [domain verification](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/verifying-your-custom-domain-for-github-pages), [Google sitemap troubleshooting](https://support.google.com/webmasters/answer/7451001).

This is a prepared migration plan, not a record that DNS was changed or the domain was connected. No paid services or advertising were purchased.
