/// The single place that knows the donation page URL.
///
/// Opened only by the «Поддержать проект» button on the «О тестере» screen;
/// no startup prompts, dialogs or other entry points exist. The button uses
/// `launchUrl` with [LaunchMode.externalApplication], so the link always
/// opens in the system browser, never inside the app.
library;

const String kBoostyUrl = 'https://boosty.to/scp073kain/donate';
