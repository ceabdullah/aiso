using Aiso.Domain.Enums;

namespace Aiso.Domain.Entities;

/// <summary>
/// A phone paired with AISO by an administrator. The phone holds a random access token; only its SHA-256 hash is
/// stored, so a database copy can't be used to sign in. Revoking ends the phone's access at once.
/// </summary>
public class MobileDevice : EntityBase
{
    /// <summary>Who the phone belongs to, e.g. "Abdullah's iPhone"; also the name on changes made from it.</summary>
    public required string Name { get; set; }

    /// <summary>Lower-case hex SHA-256 of the access token.</summary>
    public required string TokenHash { get; set; }

    /// <summary>The token's last characters, to tell tokens apart in the list.</summary>
    public required string TokenHint { get; set; }

    public AisoRole Role { get; set; } = AisoRole.Viewer;

    public string? IssuedBy { get; set; }

    public DateTime? LastUsedAtUtc { get; set; }

    public DateTime? RevokedAtUtc { get; set; }

    public string? RevokedBy { get; set; }
}
