using System.Security.Cryptography;
using System.Text;
using Aiso.Domain.Entities;
using Aiso.Domain.Enums;
using Aiso.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Aiso.Web.Services;

/// <summary>A paired phone as the Security tab lists it (never the token).</summary>
public sealed record MobileDeviceRow(Guid Id, string Name, AisoRole Role, string TokenHint, string? IssuedBy, DateTime CreatedAtUtc, DateTime? LastUsedAtUtc, DateTime? RevokedAtUtc);

/// <summary>A newly paired phone: the token is shown once and never stored.</summary>
public sealed record IssuedMobileToken(MobileDeviceRow Device, string Token);

/// <summary>The phone a valid token belongs to.</summary>
public sealed record MobileCaller(Guid Id, string Name, AisoRole Role);

/// <summary>Pairs phones for the AISO iOS app: issues random tokens, checks them, and revokes them.</summary>
public sealed class MobileDeviceService(IDbContextFactory<AisoDbContext> contextFactory, TimeProvider timeProvider)
{
    public const string TokenPrefix = "aiso_";

    /// <summary>Last-used times are written at most this often, not on every request.</summary>
    private static readonly TimeSpan TouchEvery = TimeSpan.FromMinutes(5);

    public static string NewToken() =>
        TokenPrefix + Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static string Hash(string token) =>
        Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    public async Task<IReadOnlyList<MobileDeviceRow>> ListAsync(CancellationToken ct = default)
    {
        await using var db = await contextFactory.CreateDbContextAsync(ct);
        return await db.MobileDevices.AsNoTracking()
            .OrderBy(d => d.RevokedAtUtc != null).ThenByDescending(d => d.CreatedAtUtc)
            .Select(d => new MobileDeviceRow(d.Id, d.Name, d.Role, d.TokenHint, d.IssuedBy, d.CreatedAtUtc, d.LastUsedAtUtc, d.RevokedAtUtc))
            .ToListAsync(ct);
    }

    public async Task<IssuedMobileToken> IssueAsync(string name, AisoRole role, string? user, CancellationToken ct = default)
    {
        name = name?.Trim() ?? string.Empty;
        if (name.Length is 0 or > 100)
        {
            throw new ArgumentException("Give the phone a name of up to 100 characters, e.g. “Abdullah's iPhone”.", nameof(name));
        }

        var token = NewToken();
        var device = new MobileDevice { Name = name, TokenHash = Hash(token), TokenHint = token[^4..], Role = role, IssuedBy = user };
        await using var db = await contextFactory.CreateDbContextAsync(ct);
        db.MobileDevices.Add(device);
        await db.SaveChangesAsync(ct);
        return new(new(device.Id, device.Name, device.Role, device.TokenHint, device.IssuedBy, device.CreatedAtUtc, null, null), token);
    }

    public async Task RevokeAsync(Guid id, string? user, CancellationToken ct = default)
    {
        await using var db = await contextFactory.CreateDbContextAsync(ct);
        var device = await db.MobileDevices.FirstOrDefaultAsync(d => d.Id == id, ct)
                     ?? throw new InvalidOperationException("This phone is no longer paired.");
        if (device.RevokedAtUtc is null)
        {
            device.RevokedAtUtc = timeProvider.GetUtcNow().UtcDateTime;
            device.RevokedBy = user;
            await db.SaveChangesAsync(ct);
        }
    }

    /// <summary>The phone holding this token, or null when the token is unknown or revoked.</summary>
    public async Task<MobileCaller?> ValidateAsync(string? token, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(token) || !token.StartsWith(TokenPrefix, StringComparison.Ordinal) || token.Length > 128)
        {
            return null;
        }

        var hash = Hash(token);
        await using var db = await contextFactory.CreateDbContextAsync(ct);
        var device = await db.MobileDevices.FirstOrDefaultAsync(d => d.TokenHash == hash && d.RevokedAtUtc == null, ct);
        if (device is null)
        {
            return null;
        }

        var now = timeProvider.GetUtcNow().UtcDateTime;
        if (device.LastUsedAtUtc is null || now - device.LastUsedAtUtc >= TouchEvery)
        {
            device.LastUsedAtUtc = now;
            try
            {
                await db.SaveChangesAsync(ct);
            }
            catch (DbUpdateConcurrencyException)
            {
                // Another request from the same phone recorded it first.
            }
        }

        return new(device.Id, device.Name, device.Role);
    }
}
