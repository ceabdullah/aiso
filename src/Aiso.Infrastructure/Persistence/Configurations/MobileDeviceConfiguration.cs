using Aiso.Domain.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Aiso.Infrastructure.Persistence.Configurations;

internal sealed class MobileDeviceConfiguration : IEntityTypeConfiguration<MobileDevice>
{
    public void Configure(EntityTypeBuilder<MobileDevice> builder)
    {
        builder.ConfigureBase("AISO_MOBILE_DEVICE");

        builder.Property(d => d.Name).HasMaxLength(ColumnLengths.Name).IsRequired();
        builder.Property(d => d.TokenHash).HasMaxLength(ColumnLengths.Code).IsRequired();
        builder.Property(d => d.TokenHint).HasMaxLength(16).IsRequired();
        builder.Property(d => d.Role).HasColumnName("APP_ROLE"); // ROLE is an Oracle keyword
        builder.Property(d => d.IssuedBy).HasMaxLength(ColumnLengths.Name);
        builder.Property(d => d.RevokedBy).HasMaxLength(ColumnLengths.Name);

        builder.HasIndex(d => d.TokenHash).IsUnique();
    }
}
