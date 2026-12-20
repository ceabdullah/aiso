using System.Security.Claims;
using Aiso.Domain.Enums;
using Aiso.Infrastructure.Recommendations;
using Aiso.Infrastructure.Scraping;
using Aiso.Web.Security;
using Aiso.Web.Services;

namespace Aiso.Web.Api;

/// <summary>Who the app is signed in as.</summary>
public sealed record MobileMe(string Name, AisoRole Role, bool CanEdit);

/// <summary>One suggestion, flattened for the phone (the channel by name, not the whole kit context).</summary>
public sealed record MobileSuggestion(
    string Key,
    string ChannelCode,
    string Channel,
    string Title,
    string Detail,
    SuggestionPriority Priority,
    string Category,
    string Owner,
    IReadOnlyList<string> Engines,
    string Evidence,
    SuggestionStatus Status,
    string StatusDetail,
    IReadOnlyList<EngineTip> EngineTips);

public sealed record MobileSeoIssue(string Key, string Title, string Why, int Weight, int Pages, int Total, bool SiteWide, IReadOnlyList<string> Examples, string? Note);

/// <summary>A web channel's technical SEO, without the page list.</summary>
public sealed record MobileSeoChannel(
    string Code,
    string Channel,
    string BaseUrl,
    DateTime AsOfUtc,
    decimal Health,
    decimal? PreviousHealth,
    int PagesChecked,
    IReadOnlyList<MobileSeoIssue> Issues,
    IReadOnlyList<TopicMatch> Topics);

public sealed record MobileDraft(string Draft, string? ImagePrompt);

public sealed record MobilePublished(string Url);

/// <summary>
/// The JSON API behind the AISO iOS app, under <c>/api/mobile/v1</c>. Only a paired phone's bearer token signs in
/// here (see <see cref="MobileTokenAuthenticationHandler"/>); its role decides what it may change, as on the dashboard.
/// </summary>
public static class MobileApi
{
    public const string Prefix = "/api/mobile/v1";
    public const string ViewPolicy = "MobileView";
    public const string EditPolicy = "MobileEdit";

    public static IEndpointRouteBuilder MapMobileApi(this IEndpointRouteBuilder app)
    {
        ArgumentNullException.ThrowIfNull(app);
        var api = app.MapGroup(Prefix).RequireAuthorization(ViewPolicy).DisableAntiforgery();

        api.MapGet("/me", (ClaimsPrincipal user) =>
            new MobileMe(user.Identity?.Name ?? "phone", RoleOf(user), user.IsInRole(AisoPolicies.RoleClaim(AisoRole.Analyst))));

        api.MapGet("/summary", (DashboardService dashboard, CancellationToken ct) => dashboard.GetSummaryAsync(ct));
        api.MapGet("/brand", async (DashboardService dashboard, CancellationToken ct) =>
            await dashboard.GetBrandInsightsAsync(ct) is { } brand ? Results.Ok(brand) : Results.NoContent());

        api.MapGet("/run", (DashboardService dashboard, CancellationToken ct) => dashboard.GetRunStateAsync(ct));
        api.MapPost("/run", async (DashboardService dashboard, ClaimsPrincipal user, CancellationToken ct) =>
        {
            await dashboard.RequestRunAsync(user.Identity?.Name, ct);
            return await dashboard.GetRunStateAsync(ct);
        }).RequireAuthorization(EditPolicy);

        api.MapGet("/suggestions", async (DashboardService dashboard, CancellationToken ct) =>
        {
            var feed = await dashboard.GetSuggestionFeedAsync(ct);
            return feed.Items
                .OrderBy(i => i.Suggestion.Status).ThenBy(i => i.Suggestion.Priority)
                .Select(i => new MobileSuggestion(i.Suggestion.Key, i.Channel.Code, i.Channel.DisplayName, i.Suggestion.Title, i.Suggestion.Detail,
                    i.Suggestion.Priority, i.Suggestion.Category, i.Suggestion.Owner, i.Suggestion.Engines, i.Suggestion.Evidence,
                    i.Suggestion.Status, i.Suggestion.StatusDetail, i.Suggestion.EngineTips))
                .ToList();
        });

        api.MapGet("/answers", (DashboardService dashboard, string? engine, string? channel, string? language, string? visibility, string? search, CancellationToken ct) =>
            dashboard.GetAnswersAsync(new AnswerFilter(engine, channel, language, visibility ?? "all", search), ct));
        api.MapGet("/answers/facets", async (DashboardService dashboard, CancellationToken ct) =>
        {
            var facets = await dashboard.GetAnswerFacetsAsync(ct);
            return new
            {
                Engines = facets.Engines.Select(e => new { e.Key, e.Name }),
                Channels = facets.Channels.Select(c => new { c.Code, c.Name }),
                facets.Languages,
            };
        });

        api.MapGet("/seo", async (DashboardService dashboard, CancellationToken ct) =>
            (await dashboard.GetSeoAsync(ct)).Select(s => new MobileSeoChannel(s.Code, s.DisplayName, s.BaseUrl, s.AsOfUtc, s.Audit.Health, s.PreviousHealth,
                s.Audit.PagesChecked,
                s.Audit.Issues.Select(i => SeoChecks.Find(i.Key) is { } check
                    ? new MobileSeoIssue(i.Key, check.Title, check.Why, check.Weight, i.Pages, i.Total, i.SiteWide, i.Examples, i.Note)
                    : new MobileSeoIssue(i.Key, i.Key, string.Empty, 0, i.Pages, i.Total, i.SiteWide, i.Examples, i.Note)).ToList(),
                s.Topics)).ToList());

        api.MapGet("/content", (ContentBoardService board, CancellationToken ct) => board.GetBoardAsync(ct));
        var content = api.MapGroup("/content/{id:guid}").RequireAuthorization(EditPolicy);
        content.MapPost("/draft", (ContentBoardService board, Guid id, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.RequestDraftAsync(id, user.Identity?.Name, ct)));
        content.MapPost("/save", (ContentBoardService board, Guid id, MobileDraft body, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.SaveDraftAsync(id, body.Draft, body.ImagePrompt, user.Identity?.Name, ct)));
        content.MapPost("/approve", (ContentBoardService board, Guid id, MobileDraft body, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.ApproveAsync(id, body.Draft, body.ImagePrompt, user.Identity?.Name, ct)));
        content.MapPost("/reopen", (ContentBoardService board, Guid id, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.ReopenAsync(id, user.Identity?.Name, ct)));
        content.MapPost("/published", (ContentBoardService board, Guid id, MobilePublished body, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.MarkPublishedAsync(id, body.Url, user.Identity?.Name, ct)));
        content.MapPost("/dismiss", (ContentBoardService board, Guid id, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.DismissAsync(id, user.Identity?.Name, ct)));
        content.MapPost("/restore", (ContentBoardService board, Guid id, ClaimsPrincipal user, CancellationToken ct) =>
            Change(() => board.RestoreAsync(id, user.Identity?.Name, ct)));

        return app;
    }

    private static AisoRole RoleOf(ClaimsPrincipal user) =>
        Enum.GetValues<AisoRole>().Where(r => user.IsInRole(AisoPolicies.RoleClaim(r))).DefaultIfEmpty(AisoRole.Viewer).Max();

    /// <summary>Runs a board change; a stale or invalid change becomes a message the app can show.</summary>
    private static async Task<IResult> Change(Func<Task> change)
    {
        try
        {
            await change();
            return Results.NoContent();
        }
        catch (ArgumentException ex)
        {
            return Results.Problem(ex.Message, statusCode: StatusCodes.Status400BadRequest);
        }
        catch (InvalidOperationException ex)
        {
            return Results.Problem(ex.Message, statusCode: StatusCodes.Status409Conflict);
        }
    }
}
