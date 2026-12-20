using System.Security.Claims;
using System.Text.Encodings.Web;
using Aiso.Domain.Enums;
using Aiso.Web.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.Extensions.Options;

namespace Aiso.Web.Security;

/// <summary>
/// Signs in the AISO iOS app with the bearer token of a paired phone. Used only by the mobile API, whose endpoints
/// accept this scheme alone, so the dashboard's Windows (or development) sign-in never applies to them.
/// </summary>
public sealed class MobileTokenAuthenticationHandler(
    IOptionsMonitor<AuthenticationSchemeOptions> options,
    ILoggerFactory logger,
    UrlEncoder encoder,
    MobileDeviceService devices) : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
{
    public const string SchemeName = "AisoMobile";
    public const string DeviceIdClaim = "aiso_device";

    protected override async Task<AuthenticateResult> HandleAuthenticateAsync()
    {
        var header = Request.Headers.Authorization.ToString();
        if (!header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
        {
            return AuthenticateResult.NoResult();
        }

        var caller = await devices.ValidateAsync(header["Bearer ".Length..].Trim(), Context.RequestAborted);
        if (caller is null)
        {
            return AuthenticateResult.Fail("Unknown or revoked phone.");
        }

        var identity = new ClaimsIdentity(SchemeName, ClaimTypes.Name, ClaimTypes.Role);
        identity.AddClaim(new Claim(ClaimTypes.Name, caller.Name));
        identity.AddClaim(new Claim(DeviceIdClaim, caller.Id.ToString()));

        // Roles straight from the pairing, as a role-mapping identity so the AD group mapping leaves them alone.
        var roles = new ClaimsIdentity(AisoClaimsTransformation.AuthenticationType, ClaimTypes.Name, ClaimTypes.Role);
        foreach (var role in Enum.GetValues<AisoRole>().Where(r => r <= caller.Role))
        {
            roles.AddClaim(new Claim(ClaimTypes.Role, AisoPolicies.RoleClaim(role)));
        }

        return AuthenticateResult.Success(new AuthenticationTicket(new ClaimsPrincipal([identity, roles]), SchemeName));
    }
}
