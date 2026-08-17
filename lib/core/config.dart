/// Origin of the mock CMS + CRS (GitHub Pages, `docs/` on `main`).
///
/// HTTPS by design: Android blocks cleartext traffic from API 28, and a real
/// origin is what makes the token/trust story in DECISIONS.md §3 and §6 genuine
/// rather than theatre.
///
/// TODO(afeez): confirm this matches the repo you created.
const String kCmsBaseUrl = 'https://wojuade.github.io/luxstay';

/// Hosts the WebView is allowed to navigate to. Anything else is handed to the
/// external browser — see DECISIONS.md §6.
const Set<String> kAllowedWebViewHosts = {'wojuade.github.io'};
