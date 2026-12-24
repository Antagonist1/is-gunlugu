using IsGunlugu.Core;

namespace IsGunlugu.Tests;

public sealed class UpdateCheckTests
{
    private static string Release(string tag, string asset = "IsGunlugu.exe", bool draft = false, bool pre = false, string? digest = "sha256:ABCD") =>
        $$"""
        {"tag_name":"{{tag}}","html_url":"https://github.com/x/y/releases/tag/{{tag}}","draft":{{draft.ToString().ToLower()}},"prerelease":{{pre.ToString().ToLower()}},
         "assets":[{"name":"{{asset}}","browser_download_url":"https://example.test/{{tag}}/{{asset}}"{{(digest is null ? "" : $",\"digest\":\"{digest}\"")}}}]}
        """;

    private static string List(params string[] releases) => "[" + string.Join(",", releases) + "]";

    [Fact]
    public void NewerRelease_IsOffered_WithItsHash()
    {
        var found = UpdateCheck.Newest(List(Release("v0.9.2"), Release("v0.9.1")), new Version(0, 9, 1, 101));

        Assert.NotNull(found);
        Assert.Equal("0.9.2", found!.Text);
        Assert.Equal("abcd", found.Sha256);
        Assert.EndsWith("/v0.9.2/IsGunlugu.exe", found.DownloadUrl);
    }

    [Fact]
    public void SameVersion_WithADayBuildNumber_IsNotAnUpdate()
    {
        Assert.Null(UpdateCheck.Newest(List(Release("v0.9.1")), new Version(0, 9, 1, 302)));
    }

    [Fact]
    public void HighestVersionWins_WhateverTheOrder()
    {
        var found = UpdateCheck.Newest(List(Release("v0.9.2"), Release("v0.10.0"), Release("v0.9.3")), new Version(0, 9, 1));

        Assert.Equal("0.10.0", found!.Text);
    }

    [Fact]
    public void DraftsPreReleasesAndReleasesWithoutTheExe_AreSkipped()
    {
        var json = List(Release("v1.0.0", draft: true), Release("v0.9.9", pre: true), Release("v0.9.8", asset: "notes.txt"));

        Assert.Null(UpdateCheck.Newest(json, new Version(0, 9, 1)));
    }

    [Fact]
    public void NoDigest_StillOffered_WithoutAHash()
    {
        var found = UpdateCheck.Newest(List(Release("v0.9.2", digest: null)), new Version(0, 9, 1));

        Assert.Null(found!.Sha256);
    }

    [Theory]
    [InlineData("")]
    [InlineData("not json")]
    [InlineData("{\"message\":\"rate limit\"}")]
    public void BrokenAnswer_MeansNoUpdate(string json)
    {
        Assert.Null(UpdateCheck.Newest(json, new Version(0, 9, 1)));
    }
}
