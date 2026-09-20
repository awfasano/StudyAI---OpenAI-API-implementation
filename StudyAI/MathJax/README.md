# Bundled MathJax 3.2.2

These unmodified files come from the official npm `mathjax@3.2.2` tarball. Only the combined TeX/CommonHTML component and its WOFF fonts are shipped. The Apache 2.0 license is included in LICENSE. MANIFEST.json records the tarball SHA-256 and each vendored file SHA-256; the native URL-scheme handler checks each served asset against this manifest.

Source: https://registry.npmjs.org/mathjax/-/mathjax-3.2.2.tgz
Hosting guidance: https://docs.mathjax.org/en/v3.2/web/hosting.html

The isolated web view serves only manifest-listed bundle assets through studyai-math://renderer/MathJax/. It never enables arbitrary file access. Its content policy rejects HTTP(S), connections, images, frames, and navigation. Generated text is escaped before restricted TeX processing; runtime package loading and the menu are disabled.
