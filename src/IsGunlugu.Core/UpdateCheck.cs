using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace IsGunlugu.Core;

/// <summary>The newest release on GitHub that is newer than the running version.</summary>
public sealed class UpdateInfo(Version version, string downloadUrl, string? sha256, string pageUrl)
{
    public Version Version { get; } = version;

    public string DownloadUrl { get; } = downloadUrl;

    /// <summary>Lower-case hex of the exe as GitHub computed it; null on a release that has none.</summary>
    public string? Sha256 { get; } = sha256;

    public string PageUrl { get; } = pageUrl;

    /// <summary>"0.9.2", the way the app shows its own version.</summary>
    public string Text => $"{Version.Major}.{Version.Minor}.{Version.Build}";
}

[DataContract]
internal sealed class ReleaseAsset
{
    [DataMember(Name = "name")] public string Name { get; set; } = "";
    [DataMember(Name = "browser_download_url")] public string Url { get; set; } = "";
    [DataMember(Name = "digest")] public string? Digest { get; set; }
}

[DataContract]
internal sealed class ReleaseJson
{
    [DataMember(Name = "tag_name")] public string Tag { get; set; } = "";
    [DataMember(Name = "html_url")] public string Page { get; set; } = "";
    [DataMember(Name = "draft")] public bool Draft { get; set; }
    [DataMember(Name = "prerelease")] public bool Prerelease { get; set; }
    [DataMember(Name = "assets")] public List<ReleaseAsset> Assets { get; set; } = new();
}

/// <summary>Reads GitHub's releases list and picks the update, if any. No network here: the app fetches the JSON.</summary>
public static class UpdateCheck
{
    public const string ExeName = "IsGunlugu.exe";

    /// <summary>The newest published release with the exe attached, if it is newer than <paramref name="current"/>.</summary>
    public static UpdateInfo? Newest(string json, Version current)
    {
        List<ReleaseJson>? releases;
        try
        {
            using var stream = new MemoryStream(Encoding.UTF8.GetBytes(json));
            releases = new DataContractJsonSerializer(typeof(List<ReleaseJson>)).ReadObject(stream) as List<ReleaseJson>;
        }
        catch (SerializationException)
        {
            return null;
        }

        UpdateInfo? best = null;
        foreach (var release in releases ?? new List<ReleaseJson>())
        {
            if (release.Draft || release.Prerelease || !TryVersion(release.Tag, out var version)) continue;

            var asset = release.Assets.FirstOrDefault(a => string.Equals(a.Name, ExeName, StringComparison.OrdinalIgnoreCase));
            if (asset is null || asset.Url.Length == 0) continue;

            // Only a three-part number is compared: the fourth part is the day's build, which a release never has.
            if (Triple(version) <= Triple(current) || (best is not null && Triple(version) <= Triple(best.Version))) continue;

            var digest = asset.Digest is { } d && d.StartsWith("sha256:", StringComparison.OrdinalIgnoreCase) ? d.Substring(7).ToLowerInvariant() : null;
            best = new UpdateInfo(version, asset.Url, digest, release.Page);
        }
        return best;
    }

    private static Version Triple(Version v) => new(v.Major, v.Minor, Math.Max(v.Build, 0));

    public static bool TryVersion(string text, out Version version)
    {
        text = text.Trim().TrimStart('v', 'V');
        if (Version.TryParse(text, out var parsed) && parsed.Build >= 0)
        {
            version = parsed;
            return true;
        }
        version = new Version(0, 0);
        return false;
    }
}
