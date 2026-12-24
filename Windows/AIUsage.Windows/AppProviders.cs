using System.Net.Http;

namespace AIUsage.Desktop;

// The only place that lists concrete providers for the Windows app.
internal static class AppProviders
{
    public static ProviderRegistry Create(HttpClient http, bool demo) =>
        new([new CursorProvider(http, demo), new CodexProvider(), new ClaudeProvider(demo)]);
}
