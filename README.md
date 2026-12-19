# TV PREMIUM V6

TV PREMIUM is a Flutter-based Android TV and mobile media app.

## Features
- Live TV playlists from IPTV-org combined and country/category/language grouped indexes, individual category and country lists, plus user-provided authorized M3U sources.
- Channel search, categories, favorites, caching, and playlist refresh.
- XMLTV / EPG source configuration with current and next programme information.
- Movie and series catalogue options, including TMDB metadata when the user supplies an API key.
- Playback of supported playlist entries and selected open-licensed demo media.
- Android TV Leanback launcher support and remote-friendly focus/navigation.
- Player remote shortcuts for playback, seeking or channel switching, volume, and back navigation.

## Build
The GitHub Actions workflow runs Flutter analysis and tests, builds a release APK, and uploads it as the `TV-PREMIUM-APK` artifact.

## Important notes
- Use only streams and media that you are authorized to access.
- IPTV-org category playlists (including the Movies category) are linear TV-channel lists, not an on-demand movie library. The `XXX` category is included as an adult-content playlist; use it only where lawful and keep it away from children. Free-provider discovery links may open the provider or JustWatch/TMDB; catalogue metadata does not guarantee a playable stream.
- Full season/episode stream matching is not implemented for every catalogue item.
- API keys and playlist URLs are currently stored in app preferences; do not use this build to store highly sensitive credentials.
- Web sources may load third-party content. Only add websites you trust.

## Development
V6 work is being developed on `feature/v6-epg-foundation`. The related pull request remains open and is not merged into `main`.
