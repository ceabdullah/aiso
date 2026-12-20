using Aiso.Domain.Enums;
using Aiso.Infrastructure.Persistence;
using Aiso.Web.Security;
using Aiso.Web.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Http;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;

namespace Aiso.Tests;

/// <summary>Pairing phones for the iOS app: tokens, their checks, and what a phone may do.</summary>
public sealed class MobileTests : IDisposable
{
    private readonly SqliteConnection _connection = new("DataSource=:memory:");
    private readonly MobileDeviceService _devices;

    public MobileTests()
    {
        _connection.Open();
        var factory = new Factory(_connection);
        using (var db = factory.CreateDbContext())
        {
            db.Database.EnsureCreated();
        }

        _devices = new MobileDeviceService(factory, TimeProvider.System);
    }

    public void Dispose() => _connection.Dispose();

    [Fact]
    public async Task A_paired_phone_signs_in_until_it_is_revoked()
    {
        var ct = TestContext.Current.CancellationToken;
        var issued = await _devices.IssueAsync("  Abdullah's iPhone ", AisoRole.Analyst, "admin", ct);

        Assert.StartsWith(MobileDeviceService.TokenPrefix, issued.Token, StringComparison.Ordinal);
        Assert.Equal(issued.Token[^4..], issued.Device.TokenHint);
        using (var db = new Factory(_connection).CreateDbContext())
        {
            var stored = await db.MobileDevices.SingleAsync(ct);
            Assert.Equal(MobileDeviceService.Hash(issued.Token), stored.TokenHash);
            Assert.DoesNotContain(issued.Token, stored.TokenHash, StringComparison.Ordinal);
        }

        var caller = await _devices.ValidateAsync(issued.Token, ct);
        Assert.Equal(("Abdullah's iPhone", AisoRole.Analyst), (caller!.Name, caller.Role));
        Assert.NotNull((await _devices.ListAsync(ct))[0].LastUsedAtUtc);

        Assert.Null(await _devices.ValidateAsync(issued.Token + "x", ct));
        Assert.Null(await _devices.ValidateAsync("not-a-token", ct));
        Assert.Null(await _devices.ValidateAsync(null, ct));

        await _devices.RevokeAsync(issued.Device.Id, "admin", ct);
        Assert.Null(await _devices.ValidateAsync(issued.Token, ct));
        Assert.NotNull((await _devices.ListAsync(ct))[0].RevokedAtUtc);
    }

    [Fact]
    public async Task Every_pairing_gets_its_own_token_and_needs_a_name()
    {
        var ct = TestContext.Current.CancellationToken;
        var a = await _devices.IssueAsync("A", AisoRole.Viewer, null, ct);
        var b = await _devices.IssueAsync("B", AisoRole.Viewer, null, ct);
        Assert.NotEqual(a.Token, b.Token);
        Assert.True(a.Token.Length >= 45);
        await Assert.ThrowsAsync<ArgumentException>(() => _devices.IssueAsync(" ", AisoRole.Viewer, null, ct));
    }

    [Theory]
    [InlineData(AisoRole.Viewer, false, false)]
    [InlineData(AisoRole.Analyst, true, false)]
    [InlineData(AisoRole.Administrator, true, true)]
    public async Task The_phone_gets_its_paired_role_and_the_roles_below_it(AisoRole role, bool analyst, bool admin)
    {
        var ct = TestContext.Current.CancellationToken;
        var issued = await _devices.IssueAsync("Phone", role, null, ct);

        var result = await AuthenticateAsync($"Bearer {issued.Token}");

        Assert.True(result.Succeeded);
        var user = result.Principal!;
        Assert.Equal("Phone", user.Identity!.Name);
        Assert.True(user.IsInRole(AisoPolicies.RoleClaim(AisoRole.Viewer)));
        Assert.Equal(analyst, user.IsInRole(AisoPolicies.RoleClaim(AisoRole.Analyst)));
        Assert.Equal(admin, user.IsInRole(AisoPolicies.RoleClaim(AisoRole.Administrator)));
    }

    [Fact]
    public async Task Requests_without_a_valid_token_are_not_signed_in()
    {
        Assert.True((await AuthenticateAsync(null)).None);
        Assert.True((await AuthenticateAsync("Negotiate abc")).None);
        Assert.NotNull((await AuthenticateAsync("Bearer aiso_unknown")).Failure);
    }

    private async Task<AuthenticateResult> AuthenticateAsync(string? authorization)
    {
        var handler = new MobileTokenAuthenticationHandler(new Monitor(), NullLoggerFactory.Instance, System.Text.Encodings.Web.UrlEncoder.Default, _devices);
        var context = new DefaultHttpContext();
        if (authorization is not null)
        {
            context.Request.Headers.Authorization = authorization;
        }

        await handler.InitializeAsync(new AuthenticationScheme(MobileTokenAuthenticationHandler.SchemeName, null, typeof(MobileTokenAuthenticationHandler)), context);
        return await handler.AuthenticateAsync();
    }

    private sealed class Monitor : IOptionsMonitor<AuthenticationSchemeOptions>
    {
        public AuthenticationSchemeOptions CurrentValue { get; } = new();

        public AuthenticationSchemeOptions Get(string? name) => CurrentValue;

        public IDisposable? OnChange(Action<AuthenticationSchemeOptions, string?> listener) => null;
    }

    private sealed class Factory(SqliteConnection connection) : IDbContextFactory<AisoDbContext>
    {
        public AisoDbContext CreateDbContext() => new(new DbContextOptionsBuilder<AisoDbContext>().UseSqlite(connection).Options);
    }
}
