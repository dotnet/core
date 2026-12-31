# This script allows running API-diff to generate the dotnet/core report that compares the APIs introduced between two previews, in the format expected for publishing in the dotnet/core repo.

# Prerequisites:
# - PowerShell 7.0 or later

# Usage:

# RunApiDiff.ps1
# -PreviousMajorMinor           : The 'before' .NET version: '6.0', '7.0', '8.0', etc. If not specified, inferred from existing api-diffs or discovered from -PreviousNuGetFeed.
# -PreviousPrereleaseLabel      : The prerelease label for the 'before' version (e.g., "preview.7", "rc.1"). Omit for GA releases. If not specified, inferred from existing api-diffs or discovered from -PreviousNuGetFeed.
# -CurrentMajorMinor            : The 'after' .NET version: '6.0', '7.0', '8.0', etc. If not specified, inferred from existing api-diffs or discovered from -CurrentNuGetFeed.
# -CurrentPrereleaseLabel       : The prerelease label for the 'after' version (e.g., "preview.7", "rc.1"). Omit for GA releases. If not specified, inferred from existing api-diffs or discovered from -CurrentNuGetFeed.
# -CoreRepo                     : The full path to your local clone of the dotnet/core repo. If not specified, defaults to the git repository root relative to this script.
# -TmpFolder                    : The full path to the folder where the assets will be downloaded, extracted and compared. If not specified, a temporary folder is created automatically.
# -AttributesToExcludeFilePath  : The full path to the file containing the attributes to exclude from the report. By default, it is "ApiDiffAttributesToExclude.txt" in the same folder as this script.
# -AssembliesToExcludeFilePath  : The full path to the file containing the assemblies to exclude from the report. By default, it is "ApiDiffAssembliesToExclude.txt" in the same folder as this script.
# -PreviousNuGetFeed            : The NuGet feed URL to use for downloading previous/before packages. By default, uses the dotnet-public feed.
# -CurrentNuGetFeed             : The NuGet feed URL to use for downloading current/after packages. By default, uses the dotnet-public feed.
# -ExcludeNetCore               : Switch to exclude the NETCore comparison.
# -ExcludeAspNetCore            : Switch to exclude the AspNetCore comparison.
# -ExcludeWindowsDesktop        : Switch to exclude the WindowsDesktop comparison.
# -InstallApiDiff               : Switch to install or update the ApiDiff tool from the current transport feed.
# -PreviousVersion              : Optional exact package version for the previous/before comparison (e.g., "10.0.0-preview.7.25380.108"). Overrides version search logic.
# -CurrentVersion               : Optional exact package version for the current/after comparison (e.g., "10.0.0-rc.1.25451.107"). Overrides version search logic.

# Example — simplest usage (infers next version from existing api-diffs):
# .\RunApiDiff.ps1

# Example — explicit current version:
# .\RunApiDiff.ps1 -CurrentMajorMinor 11.0 -CurrentPrereleaseLabel preview.1

# Example with exact package versions (MajorMinor and PrereleaseLabel are extracted automatically):
# .\RunApiDiff.ps1 -PreviousVersion "10.0.0-preview.7.25380.108" -CurrentVersion "10.0.0-rc.1.25451.107"

Param (
    [Parameter(Mandatory = $false)]
    [ValidatePattern("^(\d+\.\d+)?$")]
    [string]
    $PreviousMajorMinor # 7.0, 8.0, 9.0, ...
    ,
    [Parameter(Mandatory = $false)]
    [AllowEmptyString()]
    [ValidatePattern("^((?i:alpha|beta|preview|rc)\.\d+)?$")]
    [string]
    $PreviousPrereleaseLabel # "preview.7", "rc.1", etc. Omit for GA.
    ,
    [Parameter(Mandatory = $false)]
    [ValidatePattern("^(\d+\.\d+)?$")]
    [string]
    $CurrentMajorMinor # 7.0, 8.0, 9.0, ...
    ,
    [Parameter(Mandatory = $false)]
    [AllowEmptyString()]
    [ValidatePattern("^((?i:alpha|beta|preview|rc)\.\d+)?$")]
    [string]
    $CurrentPrereleaseLabel # "preview.7", "rc.1", etc. Omit for GA.
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $CoreRepo
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $TmpFolder
    ,
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]
    $AttributesToExcludeFilePath = "ApiDiffAttributesToExclude.txt"
    ,
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]
    $AssembliesToExcludeFilePath = "ApiDiffAssembliesToExclude.txt"
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $PreviousNuGetFeed
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $CurrentNuGetFeed
    ,
    [Parameter(Mandatory = $false)]
    [switch]
    $ExcludeNetCore
    ,
    [Parameter(Mandatory = $false)]
    [switch]
    $ExcludeAspNetCore
    ,
    [Parameter(Mandatory = $false)]
    [switch]
    $ExcludeWindowsDesktop
    ,
    [Parameter(Mandatory = $false)]
    [switch]
    $InstallApiDiff
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $PreviousVersion = ""
    ,
    [Parameter(Mandatory = $false)]
    [string]
    $CurrentVersion = ""
)

#######################
### Start Functions ###
#######################

$DotNetPublicFeedUrl = "https://pkgs.dev.azure.com/dnceng/public/_packaging/dotnet-public/nuget/v3/index.json"

## Parse a NuGet version string into MajorMinor and PrereleaseLabel components. Only the
## supported prerelease labels (alpha, beta, preview, rc) parse; anything else is treated as
## unparseable, so feed callers that wrap this in try/catch skip unrecognized versions.
Function ParseVersionString {
    Param (
        [string] $version,
        [string] $label
    )
    $result = @{ MajorMinor = ""; PrereleaseLabel = "" }
    If ($version -match "^([1-9][0-9]*\.[0-9]+)\.[0-9]+-((?i:alpha|beta|preview|rc)\.[0-9]+)") {
        $result.MajorMinor = $Matches[1]
        # Normalize the label casing (e.g. "RC.1" -> "rc.1") so a mixed-case feed or user
        # input yields consistent comparisons, paths, and folder names downstream.
        $result.PrereleaseLabel = $Matches[2].ToLowerInvariant()
    }
    ElseIf ($version -match "^([1-9][0-9]*\.[0-9]+)\.[0-9]+$") {
        $result.MajorMinor = $Matches[1]
        $result.PrereleaseLabel = ""
    }
    Else {
        Write-Error "Could not parse ${label}Version '$version'. Expected format: 'X.Y.Z' or 'X.Y.Z-<label>.N' (where <label> is one of alpha, beta, preview, rc) optionally followed by build metadata (e.g. '10.0.0-preview.7.25380.108', '10.0.0-rc.1.25451.107', '11.0.0-alpha.1.26058.6')." -ErrorAction Stop
    }
    Return $result
}

## Parse a PrereleaseLabel (e.g. "alpha.1", "preview.7", "rc.1") into internal
## ReleaseKind (the label word) and PreviewRCNumber components. An empty label is GA.
Function ParsePrereleaseLabel {
    Param (
        [string] $label
    )
    If ([System.String]::IsNullOrWhiteSpace($label)) {
        Return @{ ReleaseKind = "ga"; PreviewRCNumber = "0" }
    }
    If ($label -match "^(alpha|beta|preview|rc)\.(\d+)$") {
        Return @{ ReleaseKind = $Matches[1].ToLowerInvariant(); PreviewRCNumber = $Matches[2] }
    }
    Write-Error "Invalid prerelease label '$label'. Expected '<label>.N' where <label> is one of alpha, beta, preview, rc (e.g. 'alpha.1', 'preview.7', 'rc.1')." -ErrorAction Stop
}

## Get a numeric sort weight for a release milestone. Within a major, milestones sort by
## SemVer, which for .NET's prerelease labels is alphabetical (alpha < beta < preview <
## rc), then by number; GA (stable) is newest. Milestone numbers must be < 100 (enforced
## below), so each label occupies a distinct 100-wide band and the result stays < 1000
## (callers add major * 1000 to order across majors).
Function GetMilestoneSortWeight {
    Param (
        [string] $releaseKind,
        [int] $number
    )
    If ($number -lt 0 -or $number -ge 100) {
        Write-Error "Milestone number '$number' is out of range for '$releaseKind'; expected 0-99 so each prerelease label occupies a distinct 100-wide sort band." -ErrorAction Stop
    }
    Switch ($releaseKind) {
        "alpha"   { Return 100 + $number }
        "beta"    { Return 200 + $number }
        "preview" { Return 300 + $number }
        "rc"      { Return 400 + $number }
        "ga"      { Return 500 }
        default   { Write-Error "Unknown prerelease label kind '$releaseKind'; expected one of alpha, beta, preview, rc (or ga)." -ErrorAction Stop }
    }
}

## Parse an api-diff folder name (e.g., "preview1", "rc2", "alpha1", "ga") into MajorMinor and
## PrereleaseLabel. An unrecognized label returns $null so unexpected folders are skipped
## rather than being treated as a milestone (which would abort the scan downstream).
Function ParseApiDiffFolderName {
    Param (
        [string] $majorMinor,
        [string] $folderName
    )
    If ($folderName -eq "ga") {
        Return @{ MajorMinor = $majorMinor; PrereleaseLabel = "" }
    }
    If ($folderName -match "^((?i:alpha|beta|preview|rc))(\d+)$") {
        # Normalize the label casing (e.g. folder "RC1" -> "rc.1") so it matches the
        # canonical lower-case labels used by ParseVersionString and feed probing.
        Return @{ MajorMinor = $majorMinor; PrereleaseLabel = "$($Matches[1].ToLowerInvariant()).$($Matches[2])" }
    }
    Return $null
}

## Scan release-notes for the most recent api-diff and return its version info
Function FindLatestApiDiff {
    Param (
        [string] $coreRepo
    )
    $releaseNotesDir = [IO.Path]::Combine($coreRepo, "release-notes")

    # Find all version folders that have preview/*/api-diff subfolders
    $entries = @()
    ForEach ($versionDir in (Get-ChildItem -Directory $releaseNotesDir | Where-Object { $_.Name -match "^\d+\.\d+$" })) {
        $previewDir = [IO.Path]::Combine($versionDir.FullName, "preview")
        If (-not (Test-Path $previewDir)) { Continue }

        ForEach ($milestoneDir in (Get-ChildItem -Directory $previewDir)) {
            $apiDiffDir = [IO.Path]::Combine($milestoneDir.FullName, "api-diff")
            If (-not (Test-Path $apiDiffDir)) { Continue }

            $parsed = ParseApiDiffFolderName $versionDir.Name $milestoneDir.Name
            If (-not $parsed) { Continue }

            $milestoneParsed = ParsePrereleaseLabel $parsed.PrereleaseLabel
            $majorVersion = [int]($versionDir.Name.Split(".")[0])
            $sortKey = $majorVersion * 1000 + (GetMilestoneSortWeight $milestoneParsed.ReleaseKind ([int]$milestoneParsed.PreviewRCNumber))

            $entries += @{ MajorMinor = $parsed.MajorMinor; PrereleaseLabel = $parsed.PrereleaseLabel; SortKey = $sortKey }
        }
    }

    If ($entries.Count -eq 0) { Return $null }

    Return ($entries | Sort-Object { $_.SortKey } | Select-Object -Last 1)
}

## Probe the NuGet feed to find the next version after a given milestone
Function GetNextVersionFromFeed {
    Param (
        [string] $majorMinor,
        [string] $prereleaseLabel,
        [string] $feedUrl
    )

    $currentParsed = ParsePrereleaseLabel $prereleaseLabel
    $currentWeight = GetMilestoneSortWeight $currentParsed.ReleaseKind ([int]$currentParsed.PreviewRCNumber)

    $serviceIndex = Invoke-RestMethod -Uri $feedUrl
    $flatContainer = $serviceIndex.resources | Where-Object { $_.'@type' -match 'PackageBaseAddress' } | Select-Object -First 1
    If (-not $flatContainer) { Return $null }

    $baseUrl = $flatContainer.'@id'
    $versionsUrl = "${baseUrl}microsoft.netcore.app.ref/index.json"

    try {
        $versionsResult = Invoke-RestMethod -Uri $versionsUrl
    }
    catch { Return $null }

    If (-not $versionsResult.versions -or $versionsResult.versions.Count -eq 0) { Return $null }

    # Find versions for the same MajorMinor that come after the current milestone
    $candidates = @()
    ForEach ($v in $versionsResult.versions) {
        $parsed = $null
        try { $parsed = ParseVersionString $v "probe" } catch { Continue }
        If ($parsed.MajorMinor -ne $majorMinor) { Continue }

        $milestoneParsed = ParsePrereleaseLabel $parsed.PrereleaseLabel
        $weight = GetMilestoneSortWeight $milestoneParsed.ReleaseKind ([int]$milestoneParsed.PreviewRCNumber)
        If ($weight -gt $currentWeight) {
            $candidates += @{ MajorMinor = $parsed.MajorMinor; PrereleaseLabel = $parsed.PrereleaseLabel; Weight = $weight }
        }
    }

    If ($candidates.Count -gt 0) {
        Return ($candidates | Sort-Object { $_.Weight } | Select-Object -First 1)
    }

    # No newer milestone found on the same major — try the next major
    $nextMajor = [int]($majorMinor.Split(".")[0]) + 1
    $nextMajorMinor = "$nextMajor.0"

    Write-Color cyan "No newer milestone found for $majorMinor on feed. Probing for $nextMajorMinor..."

    try {
        $nextServiceIndex = Invoke-RestMethod -Uri $feedUrl
        $nextFlatContainer = $nextServiceIndex.resources | Where-Object { $_.'@type' -match 'PackageBaseAddress' } | Select-Object -First 1
        If (-not $nextFlatContainer) { Return $null }

        $nextBaseUrl = $nextFlatContainer.'@id'
        $nextVersionsUrl = "${nextBaseUrl}microsoft.netcore.app.ref/index.json"
        $nextVersionsResult = Invoke-RestMethod -Uri $nextVersionsUrl

        If ($nextVersionsResult.versions -and $nextVersionsResult.versions.Count -gt 0) {
            ForEach ($v in $nextVersionsResult.versions) {
                $parsed = $null
                try { $parsed = ParseVersionString $v "probe" } catch { Continue }
                If ($parsed.MajorMinor -eq $nextMajorMinor) {
                    Return @{ MajorMinor = $parsed.MajorMinor; PrereleaseLabel = $parsed.PrereleaseLabel }
                }
            }
        }
    }
    catch {
        Write-Color yellow "Could not probe next major feed: $_"
    }

    Return $null
}

Function DiscoverVersionFromFeed {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $feedUrl
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $label # "Previous" or "Current", for error messages
        ,
        [Parameter(Mandatory = $false)]
        [ValidateSet("NETCore", "AspNetCore", "WindowsDesktop")]
        [string]
        $sdkName = "NETCore"
    )

    $refPackageName = "Microsoft.$sdkName.App.Ref"
    $pkgIdLower = $refPackageName.ToLower()

    Write-Color cyan "Discovering $label version of $refPackageName from feed '$feedUrl'..."

    $serviceIndex = Invoke-RestMethod -Uri $feedUrl
    $flatContainer = $serviceIndex.resources | Where-Object { $_.'@type' -match 'PackageBaseAddress' } | Select-Object -First 1

    If (-not $flatContainer) {
        Write-Error "Could not find PackageBaseAddress endpoint in feed '$feedUrl'. Please specify -${label}MajorMinor and -${label}PrereleaseLabel explicitly." -ErrorAction Stop
    }

    $baseUrl = $flatContainer.'@id'
    $versionsUrl = "${baseUrl}${pkgIdLower}/index.json"
    $versionsResult = Invoke-RestMethod -Uri $versionsUrl

    If (-not $versionsResult.versions -or $versionsResult.versions.Count -eq 0) {
        Write-Error "No versions of $refPackageName found on feed '$feedUrl'. Please specify -${label}MajorMinor and -${label}PrereleaseLabel explicitly." -ErrorAction Stop
    }

    # The NuGet flat container API does not guarantee the order of the versions
    # array, so parse and sort explicitly to find the latest version.
    $candidates = @()
    ForEach ($v in $versionsResult.versions) {
        $parsed = $null
        try { $parsed = ParseVersionString $v "probe" } catch { Continue }
        $mm = $parsed.MajorMinor.Split(".")
        $milestoneParsed = ParsePrereleaseLabel $parsed.PrereleaseLabel
        $weight = GetMilestoneSortWeight $milestoneParsed.ReleaseKind ([int]$milestoneParsed.PreviewRCNumber)
        $candidates += [PSCustomObject]@{
            Version = $v
            Major   = [int]$mm[0]
            Minor   = [int]$mm[1]
            Weight  = $weight
            # Include the original string so exact build numbers participate in the sort
            # after Major, Minor, Weight. System.Version cannot parse Semantic Version 2.0
            # labels with multiple dots ("-preview.1.25050.1"), but padding the string
            # ensures "100" sorts after "99".
            SortableVersion = [regex]::Replace($v, "\d+", { $args[0].Value.PadLeft(10, '0') })
        }
    }

    If ($candidates.Count -eq 0) {
        Write-Error "No parseable versions of $refPackageName found on feed '$feedUrl'. Please specify -${label}MajorMinor and -${label}PrereleaseLabel explicitly." -ErrorAction Stop
    }

    $latest = $candidates | Sort-Object -Property Major, Minor, Weight, SortableVersion -Descending | Select-Object -First 1
    $latestVersion = $latest.Version
    Write-Color cyan "Latest $refPackageName version on feed: $latestVersion"

    Return ParseVersionString $latestVersion $label
}

Function Write-Color {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    Param (
        [ValidateNotNullOrEmpty()]
        [string] $newColor
    )

    If ($args) {
        Write-Host ($args -join ' ') -ForegroundColor $newColor
    }
    Else {
        $input | ForEach-Object { Write-Host $_ -ForegroundColor $newColor }
    }
}

Function VerifyPathOrExit {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $path
    )

    If (-Not (Test-Path -Path $path)) {
        Write-Error "The path '$path' does not exist." -ErrorAction Stop
    }
}

Function RemoveFolderIfExists {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $path
    )

    If (Test-Path -Path $path) {
        Write-Color yellow "Removing existing folder: $path"
        # 'Remove-Item -Recurse' intermittently fails on .NET/Linux with
        # "Directory ... is not empty" when a child (for example an extracted
        # nupkg's _rels folder) is still being enumerated as the parent is
        # removed. This reproduces reliably when a shared temp folder such as
        # Microsoft.NETCore.App.Before is recreated to stage reference assemblies
        # for a second SDK. Use the framework recursive delete with a bounded
        # retry so a transient failure never aborts the entire diff run.
        For ($attempt = 1; ; $attempt++) {
            Try {
                [System.IO.Directory]::Delete($path, $true)
                Break
            }
            Catch {
                If (-Not (Test-Path -Path $path)) { Break }
                If ($attempt -ge 5) { Throw }
                Start-Sleep -Milliseconds 200
            }
        }
    }
}

Function RecreateFolder {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $path
    )

    RemoveFolderIfExists $path

    Write-Color cyan "Creating new folder: $path"
    New-Item -ItemType Directory -Path $path
}

Function VerifyCountDlls {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $path
    )

    VerifyPathOrExit $path

    $count = (Get-ChildItem -Path $path -Filter "*.dll" | Measure-Object).Count
    If ($count -eq 0) {
        Write-Error "There are no DLL files inside the folder." -ErrorAction Stop
    }
}

Function GetDotNetFullName {
    Param (
        [Parameter(Mandatory = $true)]
        [bool]
        $IsComparingReleases
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $dotNetVersion # 7.0, 8.0, 9.0, ...
        ,
        [Parameter(Mandatory = $true)]
        [string]
        $releaseKind
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("(\d+)?")]
        [string]
        $previewNumberVersion # 0, 1, 2, 3, ...
    )

    If ($IsComparingReleases) {
        Return "$dotNetVersion.$previewNumberVersion"
    }

    If ($releaseKind -eq "ga") {
        If ($previewNumberVersion -eq "0") {
            # Example: Don't return "7.0-ga0", instead just return "7.0-ga"
            Return "$dotNetVersion-$releaseKind"
        }

        # Examples: Don't include "ga", instead just return "7.0.1", "7.0.2"
        Return "$dotNetVersion.$previewNumberVersion"
    }

    # Examples: "7.0-preview5", "7.0-rc2", "7.0-ga"
    Return "$dotNetVersion-$releaseKind$previewNumberVersion"
}

Function GetDotNetFriendlyName {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $DotNetVersion # 7.0, 8.0, 9.0, ...
        ,
        [Parameter(Mandatory = $true)]
        [string]
        $releaseKind
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("(\d+)?")]
        [string]
        $PreviewNumberVersion # 0, 1, 2, 3, ...
    )

    # RC and GA get special casing; every other label (preview, alpha, beta, ...) is
    # rendered as its title-cased name.
    If ($releaseKind -eq "ga") {
        If ($PreviewNumberVersion -eq 0) {
            # Example: Don't return ".NET 7.0 GA 0", instead just return ".NET 7.0 GA"
            Return ".NET $DotNetVersion GA"
        }

        # Examples: Don't include "ga", instead just return ".NET 7.0.1", ".NET 7.0.2"
        Return ".NET $DotNetVersion.$PreviewNumberVersion"
    }

    $friendlyPreview = If ($releaseKind -eq "rc") {
        "RC"
    }
    Else {
        # "preview" -> "Preview", "alpha" -> "Alpha", "beta" -> "Beta"
        $releaseKind.Substring(0, 1).ToUpperInvariant() + $releaseKind.Substring(1)
    }

    # Examples: ".NET 7.0 Preview 5", ".NET 7.0 RC 2", ".NET 11.0 Alpha 1"
    Return ".NET $DotNetVersion $friendlyPreview $PreviewNumberVersion"
}

Function GetReleaseKindFolderName {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $dotNetVersion # 7.0, 8.0, 9.0, ...
        ,
        [Parameter(Mandatory = $true)]
        [string]
        $releaseKind
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("(\d+)?")]
        [string]
        $previewNumberVersion # 0, 1, 2, 3, ...
    )

    If ($releaseKind -eq "ga") {
        If ($previewNumberVersion -eq "0") {
            # return "ga", not "ga0"
            Return $releaseKind
        }

        # return "7.0.1", "7.0.2", not "ga1, ga2"
        Return "$dotNetVersion.$previewNumberVersion"
    }

    Return "$releaseKind$previewNumberVersion"
}

Function GetPreviewFolderPath {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $rootFolder
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $dotNetVersion # 7.0, 8.0, 9.0, ...
        ,
        [Parameter(Mandatory = $true)]
        [string]
        $releaseKind
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("(\d+)?")]
        [string]
        $previewNumberVersion # 0, 1, 2, 3, ...
        ,
        [Parameter(Mandatory = $true)]
        [bool]
        $IsComparingReleases # True when comparing 8.0 GA with 9.0 GA
    )

    $prefixFolder = [IO.Path]::Combine($rootFolder, "release-notes", $dotNetVersion)
    $apiDiffFolderName = "api-diff"

    If ($IsComparingReleases) {
        Return [IO.Path]::Combine($prefixFolder, "$dotNetVersion.$previewNumberVersion", $apiDiffFolderName)
    }

    $releaseKindFolderName = GetReleaseKindFolderName -dotNetVersion $dotNetVersion -releaseKind $releaseKind -previewNumberVersion $previewNumberVersion
    Return [IO.Path]::Combine($prefixFolder, "preview", $releaseKindFolderName, $apiDiffFolderName)
}

Function RunApiDiff {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $apiDiffExe
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $outputFolder
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $beforeFolder
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $afterFolder
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $tableOfContentsFileNamePrefix
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $assembliesToExclude
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $attributesToExclude
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $beforeFriendlyName
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $afterFriendlyName
        ,
        [Parameter(Mandatory = $false)]
        [string]
        $beforeReferenceFolder = ""
        ,
        [Parameter(Mandatory = $false)]
        [string]
        $afterReferenceFolder = ""
    )

    VerifyPathOrExit $apiDiffExe
    VerifyPathOrExit $beforeFolder
    VerifyPathOrExit $afterFolder

    $referenceParams = @()
    if (-not [string]::IsNullOrEmpty($beforeReferenceFolder) -and -not [string]::IsNullOrEmpty($afterReferenceFolder)) {
        VerifyPathOrExit $beforeReferenceFolder
        VerifyPathOrExit $afterReferenceFolder
        $referenceParams = @('-rb', $beforeReferenceFolder, '-ra', $afterReferenceFolder)
    }

    $arguments = @('-b', $beforeFolder, '-a', $afterFolder, '-o', $outputFolder, '-tc', $tableOfContentsFileNamePrefix, '-eas', $assembliesToExclude, '-eattrs', $attributesToExclude, '-bfn', $beforeFriendlyName, '-afn', $afterFriendlyName) + $referenceParams
    Write-Color yellow "& $apiDiffExe $arguments"
    & $apiDiffExe @arguments
}

Function CreateReadme {
    Param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $previewFolderPath
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $dotNetFriendlyName
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $dotNetFullName
        ,
        [Parameter(Mandatory = $true)]
        [string[]]
        $sdkNames
    )

    $readmePath = [IO.Path]::Combine($previewFolderPath, "README.md")
    If (Test-Path -Path $readmePath) {
        Remove-Item -Path $readmePath
    }
    New-Item -ItemType File $readmePath

    Add-Content $readmePath "# $dotNetFriendlyName API Changes"
    Add-Content $readmePath ""
    Add-Content $readmePath "The following API changes were made in $($dotNetFriendlyName):"
    Add-Content $readmePath ""
    ForEach ($sdk in $sdkNames) {
        Add-Content $readmePath "- [Microsoft.$sdk.App](./Microsoft.$sdk.App/$dotNetFullName.md)"
    }
}

Function DownloadPackage {
    Param
    (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $nuGetFeed
        ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $tmpFolder
        ,
        [Parameter(Mandatory = $true)]
        [ValidateSet("NETCore", "AspNetCore", "WindowsDesktop")]
        [string]
        $sdkName
        ,
        [Parameter(Mandatory = $true)]
        [ValidateSet("Before", "After")]
        [string]
        $beforeOrAfter
        ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $dotNetVersion
        ,
        [Parameter(Mandatory = $false)]
        [ValidatePattern("^([A-Za-z]+)?$")]
        [string]
        $releaseKind = ""
        ,
        [Parameter(Mandatory = $false)]
        [string]
        $previewNumberVersion = ""
        ,
        [Parameter(Mandatory = $false)]
        [string]
        $version = ""
        ,
        [ref]
        $resultingPath
    )

    $fullSdkName = "Microsoft.$sdkName.App"
    $destinationFolder = [IO.Path]::Combine($tmpFolder, "$fullSdkName.$beforeOrAfter")
    RecreateFolder $destinationFolder

    $refPackageName = "$fullSdkName.Ref"

    # Get service index and flat2 base URL (used for both version search and download)
    $serviceIndex = Invoke-RestMethod -Uri $nuGetFeed
    $flatContainer = $serviceIndex.resources | Where-Object { $_.'@type' -match 'PackageBaseAddress' } | Select-Object -First 1
    $flatBaseUrl = If ($flatContainer) { $flatContainer.'@id' } Else { "" }

    # If exact version is provided, use it directly
    If (-Not ([System.String]::IsNullOrWhiteSpace($version))) {
        Write-Color cyan "Using exact package version: $version"
    }
    Else {
        If ([System.String]::IsNullOrWhiteSpace($releaseKind) -or [System.String]::IsNullOrWhiteSpace($previewNumberVersion)) {
            Write-Error "Either -version or both -releaseKind and -previewNumberVersion must be provided to DownloadPackage." -ErrorAction Stop
        }

        # Search for the package version. Use an anchored regex so e.g. preview.1 does not
        # match multi-digit milestones such as preview.10 or preview.11.
        $searchTerm = ""
        $versionPattern = ""
        If ($releaseKind -eq "ga") {
            $searchTerm = "$dotNetVersion.$previewNumberVersion"
            $versionPattern = "^$([regex]::Escape("$dotNetVersion.$previewNumberVersion"))$"
        }
        Else {
            $searchTerm = "$dotNetVersion.*-$releaseKind.$previewNumberVersion*"
            $versionPattern = "^$([regex]::Escape($dotNetVersion))\.\d+-$([regex]::Escape("$releaseKind.$previewNumberVersion"))(\.|$)"
        }

        # Try flat2 (PackageBaseAddress) first — works reliably on all feeds including per-build shipping feeds
        $version = ""

        If ($flatBaseUrl) {
            $pkgIdLower = $refPackageName.ToLower()
            $versionsUrl = "$flatBaseUrl$pkgIdLower/index.json"
            Write-Color cyan "Searching for package '$refPackageName' matching '$searchTerm' via flat2 in feed '$nuGetFeed'..."

            try {
                $versionsResult = Invoke-RestMethod -Uri $versionsUrl
                $matchingVersions = @($versionsResult.versions | Where-Object { $_ -match $versionPattern } | Sort-Object { [regex]::Replace($_, "\d+", { $args[0].Value.PadLeft(10, '0') }) } -Descending)

                If ($matchingVersions.Count -gt 0) {
                    $version = $matchingVersions[0]
                    Write-Color green "Found version '$version' via flat2."
                }
            }
            catch {
                Write-Color yellow "Flat2 lookup failed for '$refPackageName': $_"
            }
        }

        # Fall back to SearchQueryService if flat2 didn't find a match
        If ([System.String]::IsNullOrWhiteSpace($version)) {
            Write-Color cyan "Searching for package '$refPackageName' matching '$searchTerm' via search in feed '$nuGetFeed'..."

            $searchQueryService = $serviceIndex.resources | Where-Object { $_.'@type' -match 'SearchQueryService' } | Select-Object -First 1

            if (-not $searchQueryService) {
                Write-Error "Could not find SearchQueryService endpoint in feed '$nuGetFeed'" -ErrorAction Stop
            }

            $searchUrl = $searchQueryService.'@id'

            $searchParams = @{
                Uri = "$searchUrl`?q=$refPackageName&prerelease=true&take=1"
            }

            $searchResults = Invoke-RestMethod @searchParams

            If (-not $searchResults.data -or $searchResults.data.Count -eq 0) {
                Write-Error "No NuGet packages found with ref package name '$refPackageName' in feed '$nuGetFeed'" -ErrorAction Stop
            }

            $package = $searchResults.data | Where-Object { $_.id -eq $refPackageName } | Select-Object -First 1

            If (-not $package) {
                Write-Error "Package '$refPackageName' not found in search results" -ErrorAction Stop
            }

            # Filter versions matching search term
            $matchingVersions = @($package.versions | Where-Object { $_.version -match $versionPattern } | Sort-Object { [regex]::Replace($_.version, "\d+", { $args[0].Value.PadLeft(10, '0') }) } -Descending)

            If ($matchingVersions.Count -eq 0) {
                Write-Error "No NuGet packages found with search term '$searchTerm'." -ErrorAction Stop
            }

            $version = $matchingVersions[0].version
        }
    }

    $nupkgFile = [IO.Path]::Combine($tmpFolder, "$refPackageName.$version.nupkg")

    If (-Not(Test-Path -Path $nupkgFile)) {
        # Construct download URL using flat2 base URL from the service index
        $pkgIdLower = $refPackageName.ToLower()
        If ($flatBaseUrl) {
            $nupkgUrl = "$flatBaseUrl$pkgIdLower/$version/$pkgIdLower.$version.nupkg"
        }
        Else {
            Write-Error "Could not determine download URL for package '$refPackageName' version '$version'. No PackageBaseAddress endpoint found in feed '$nuGetFeed'." -ErrorAction Stop
        }

        Write-Color yellow "Downloading '$nupkgUrl' to '$nupkgFile'..."
        Invoke-WebRequest -Uri $nupkgUrl -OutFile $nupkgFile
        VerifyPathOrExit $nupkgFile
    }
    Else {
        Write-Color green "File '$nupkgFile' already exists locally. Skipping re-download."
    }

    Expand-Archive -Path $nupkgFile -DestinationPath $destinationFolder -ErrorAction Stop

    # The ref pack stores its assemblies under ref/net<TFM>. Normally <TFM> matches the
    # package's own major.minor (e.g. net11.0 for an 11.0.0-* pack), but the earliest builds
    # of a new major still carry the PREVIOUS major's TFM folder until the in-repo TFM bump
    # lands (e.g. 11.0.0-alpha.1 ships ref/net10.0). Prefer the expected folder; otherwise
    # fall back to whichever net<X> folder the pack actually contains so early alphas still diff.
    $refRoot = [IO.Path]::Combine($destinationFolder, "ref")
    VerifyPathOrExit $refRoot
    $dllPath = [IO.Path]::Combine($refRoot, "net$dotNetVersion")
    If (-Not (Test-Path -Path $dllPath)) {
        $netFolders = @(Get-ChildItem -Path $refRoot -Directory -Filter "net*" | Sort-Object { [regex]::Replace($_.Name, "\d+", { $args[0].Value.PadLeft(10, '0') }) })
        If ($netFolders.Count -gt 0) {
            Write-Color yellow "Expected 'ref/net$dotNetVersion' not found in $refPackageName $version; using '$($netFolders[-1].Name)' (early-prerelease TFM lag)."
            $dllPath = $netFolders[-1].FullName
        }
    }
    VerifyPathOrExit $dllPath
    VerifyCountDlls $dllPath
    $resultingPath.value = $dllPath
}

Function ProcessSdk
{
    Param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $sdkName
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $previewFolderPath
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $tmpFolder
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $previousNuGetFeed
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $currentNuGetFeed
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $apiDiffExe
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $currentDotNetFullName
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $assembliesToExclude
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $attributesToExclude
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $previousDotNetFriendlyName
    ,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $currentDotNetFriendlyName
    ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $previousMajorMinor
    ,
        [Parameter(Mandatory = $true)]
        [string]
        $previousReleaseKind
    ,
        [Parameter(Mandatory = $true)]
        [string]
        $previousPreviewRCNumber
    ,
        [Parameter(Mandatory = $true)]
        [ValidatePattern("\d+\.\d")]
        [string]
        $currentMajorMinor
    ,
        [Parameter(Mandatory = $true)]
        [string]
        $currentReleaseKind
    ,
        [Parameter(Mandatory = $true)]
        [string]
        $currentPreviewRCNumber
    ,
        [Parameter(Mandatory = $false)]
        [string]
        $previousVersion = ""
    ,
        [Parameter(Mandatory = $false)]
        [string]
        $currentVersion = ""
    )

    # For non-NETCore SDKs, don't pass exact NETCore version — versions may differ across frameworks (pre-.NET 10)
    $sdkPreviousVersion = If ($sdkName -eq "NETCore") { $previousVersion } Else { "" }
    $sdkCurrentVersion = If ($sdkName -eq "NETCore") { $currentVersion } Else { "" }

    $beforeDllFolder = ""
    DownloadPackage -nuGetFeed $previousNuGetFeed -tmpFolder $tmpFolder -sdkName $sdkName -beforeOrAfter "Before" -dotNetVersion $previousMajorMinor -releaseKind $previousReleaseKind -previewNumberVersion $previousPreviewRCNumber -version $sdkPreviousVersion -resultingPath ([ref]$beforeDllFolder)
    VerifyPathOrExit $beforeDllFolder

    $afterDllFolder = ""
    DownloadPackage -nuGetFeed $currentNuGetFeed -tmpFolder $tmpFolder -sdkName $sdkName -beforeOrAfter "After" -dotNetVersion $currentMajorMinor -releaseKind $currentReleaseKind -previewNumberVersion $currentPreviewRCNumber -version $sdkCurrentVersion -resultingPath ([ref]$afterDllFolder)
    VerifyPathOrExit $afterDllFolder

    # For AspNetCore and WindowsDesktop, also download NETCore references to provide core assemblies
    $beforeReferenceFolder = ""
    $afterReferenceFolder = ""
    if ($sdkName -eq "AspNetCore" -or $sdkName -eq "WindowsDesktop") {
        DownloadPackage -nuGetFeed $previousNuGetFeed -tmpFolder $tmpFolder -sdkName "NETCore" -beforeOrAfter "Before" -dotNetVersion $previousMajorMinor -releaseKind $previousReleaseKind -previewNumberVersion $previousPreviewRCNumber -version $previousVersion -resultingPath ([ref]$beforeReferenceFolder)
        VerifyPathOrExit $beforeReferenceFolder

        DownloadPackage -nuGetFeed $currentNuGetFeed -tmpFolder $tmpFolder -sdkName "NETCore" -beforeOrAfter "After" -dotNetVersion $currentMajorMinor -releaseKind $currentReleaseKind -previewNumberVersion $currentPreviewRCNumber -version $currentVersion -resultingPath ([ref]$afterReferenceFolder)
        VerifyPathOrExit $afterReferenceFolder
    }

    $targetFolder = [IO.Path]::Combine($previewFolderPath, "Microsoft.$sdkName.App")
    RecreateFolder $targetFolder

    RunApiDiff -apiDiffExe $apiDiffExe -outputFolder $targetFolder -beforeFolder $beforeDllFolder -afterFolder $afterDllFolder -tableOfContentsFileNamePrefix $currentDotNetFullName -assembliesToExclude $assembliesToExclude -attributesToExclude $attributesToExclude -beforeFriendlyName $previousDotNetFriendlyName -afterFriendlyName $currentDotNetFriendlyName -beforeReferenceFolder $beforeReferenceFolder -afterReferenceFolder $afterReferenceFolder
}

#####################
### End Functions ###
#####################

#######################
### Start Execution ###
#######################

if ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Error "This script requires PowerShell 7.0 or later.  See  https://aka.ms/PSWindows for instructions." -ErrorAction Stop
}

## Resolve CoreRepo and scriptDir early (needed for api-diff scanning and exclude file paths)
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

If ([System.String]::IsNullOrWhiteSpace($CoreRepo)) {
    try {
        $CoreRepo = git -C $scriptDir rev-parse --show-toplevel 2>$null
    }
    catch {
        # git command may fail if not in a repo; ignore
        $null = $null
    }

    If ([System.String]::IsNullOrWhiteSpace($CoreRepo)) {
        Write-Error "Could not determine the git repository root from '$scriptDir'. Please specify -CoreRepo explicitly." -ErrorAction Stop
    }

    Write-Color cyan "Using git repo root: $CoreRepo"
}

$CoreRepo = [System.IO.Path]::GetFullPath((Resolve-Path $CoreRepo).Path)

## Extract MajorMinor and PrereleaseLabel from explicit Version parameters if provided
If (-not [System.String]::IsNullOrWhiteSpace($PreviousVersion)) {
    $parsed = ParseVersionString $PreviousVersion "Previous"
    If ([System.String]::IsNullOrWhiteSpace($PreviousMajorMinor)) { $PreviousMajorMinor = $parsed.MajorMinor }
    If ([System.String]::IsNullOrWhiteSpace($PreviousPrereleaseLabel)) { $PreviousPrereleaseLabel = $parsed.PrereleaseLabel }
    Write-Color green "Parsed from PreviousVersion: MajorMinor=$PreviousMajorMinor, PrereleaseLabel=$(If ($PreviousPrereleaseLabel) { $PreviousPrereleaseLabel } Else { 'GA' })"
}

If (-not [System.String]::IsNullOrWhiteSpace($CurrentVersion)) {
    $parsed = ParseVersionString $CurrentVersion "Current"
    If ([System.String]::IsNullOrWhiteSpace($CurrentMajorMinor)) { $CurrentMajorMinor = $parsed.MajorMinor }
    If ([System.String]::IsNullOrWhiteSpace($CurrentPrereleaseLabel)) { $CurrentPrereleaseLabel = $parsed.PrereleaseLabel }
    Write-Color green "Parsed from CurrentVersion: MajorMinor=$CurrentMajorMinor, PrereleaseLabel=$(If ($CurrentPrereleaseLabel) { $CurrentPrereleaseLabel } Else { 'GA' })"
}

## Infer current and previous versions from existing api-diffs if not provided
If ([System.String]::IsNullOrWhiteSpace($CurrentMajorMinor) -and [System.String]::IsNullOrWhiteSpace($CurrentPrereleaseLabel) -and [System.String]::IsNullOrWhiteSpace($CurrentNuGetFeed)) {
    $latestApiDiff = FindLatestApiDiff $CoreRepo
    If ($latestApiDiff) {
        $latestDesc = If ($latestApiDiff.PrereleaseLabel) { "$($latestApiDiff.MajorMinor)-$($latestApiDiff.PrereleaseLabel)" } Else { "$($latestApiDiff.MajorMinor) GA" }
        Write-Color cyan "Latest existing api-diff: $latestDesc"

        # Probe the feed for the next version after the latest api-diff
        $next = GetNextVersionFromFeed -majorMinor $latestApiDiff.MajorMinor -prereleaseLabel $latestApiDiff.PrereleaseLabel -feedUrl $DotNetPublicFeedUrl

        If ($next) {
            $CurrentMajorMinor = $next.MajorMinor
            $CurrentPrereleaseLabel = $next.PrereleaseLabel
            $nextDesc = If ($CurrentPrereleaseLabel) { "$CurrentMajorMinor-$CurrentPrereleaseLabel" } Else { "$CurrentMajorMinor GA" }
            Write-Color green "Discovered next version from feed: $nextDesc"
        } Else {
            Write-Error "Could not discover the next version from feed '$DotNetPublicFeedUrl' after $latestDesc. Specify -CurrentMajorMinor and -CurrentPrereleaseLabel explicitly." -ErrorAction Stop
        }

        # Also infer previous from the latest api-diff if not explicitly provided
        If ([System.String]::IsNullOrWhiteSpace($PreviousMajorMinor) -and [System.String]::IsNullOrWhiteSpace($PreviousPrereleaseLabel) -and [System.String]::IsNullOrWhiteSpace($PreviousVersion)) {
            $PreviousMajorMinor = $latestApiDiff.MajorMinor
            $PreviousPrereleaseLabel = $latestApiDiff.PrereleaseLabel
            Write-Color green "Inferred previous version: $latestDesc"
        }
    }
}

## Default CurrentNuGetFeed and PreviousNuGetFeed to the dotnet-public feed if not provided
If ([System.String]::IsNullOrWhiteSpace($CurrentNuGetFeed)) {
    $CurrentNuGetFeed = $DotNetPublicFeedUrl
    Write-Color cyan "Using default current feed: $CurrentNuGetFeed"
}

If ([System.String]::IsNullOrWhiteSpace($PreviousNuGetFeed)) {
    $PreviousNuGetFeed = $DotNetPublicFeedUrl
    Write-Color cyan "Using default previous feed: $PreviousNuGetFeed"
}

## Discover version info from feeds if not provided
If ([System.String]::IsNullOrWhiteSpace($PreviousMajorMinor) -and [System.String]::IsNullOrWhiteSpace($PreviousPrereleaseLabel)) {
    $discovered = DiscoverVersionFromFeed $PreviousNuGetFeed "Previous"
    $PreviousMajorMinor = $discovered.MajorMinor
    $PreviousPrereleaseLabel = $discovered.PrereleaseLabel
    Write-Color green "Discovered previous: $PreviousMajorMinor $(If ($PreviousPrereleaseLabel) { $PreviousPrereleaseLabel } Else { 'GA' })"
} ElseIf ([System.String]::IsNullOrWhiteSpace($PreviousMajorMinor)) {
    $discovered = DiscoverVersionFromFeed $PreviousNuGetFeed "Previous"
    $PreviousMajorMinor = $discovered.MajorMinor
    Write-Color green "Discovered previous major.minor: $PreviousMajorMinor"
}

If ([System.String]::IsNullOrWhiteSpace($CurrentMajorMinor) -and [System.String]::IsNullOrWhiteSpace($CurrentPrereleaseLabel)) {
    $discovered = DiscoverVersionFromFeed $CurrentNuGetFeed "Current"
    $CurrentMajorMinor = $discovered.MajorMinor
    $CurrentPrereleaseLabel = $discovered.PrereleaseLabel
    Write-Color green "Discovered current: $CurrentMajorMinor $(If ($CurrentPrereleaseLabel) { $CurrentPrereleaseLabel } Else { 'GA' })"
} ElseIf ([System.String]::IsNullOrWhiteSpace($CurrentMajorMinor)) {
    $discovered = DiscoverVersionFromFeed $CurrentNuGetFeed "Current"
    $CurrentMajorMinor = $discovered.MajorMinor
    Write-Color green "Discovered current major.minor: $CurrentMajorMinor"
}

## Parse prerelease labels into internal variables used by the rest of the script
$previousParsed = ParsePrereleaseLabel $PreviousPrereleaseLabel
$PreviousReleaseKind = $previousParsed.ReleaseKind
$PreviousPreviewRCNumber = $previousParsed.PreviewRCNumber

$currentParsed = ParsePrereleaseLabel $CurrentPrereleaseLabel
$CurrentReleaseKind = $currentParsed.ReleaseKind
$CurrentPreviewRCNumber = $currentParsed.PreviewRCNumber

# Validate required values are present
If ([System.String]::IsNullOrWhiteSpace($PreviousMajorMinor)) {
    Write-Error "PreviousMajorMinor is required. Specify it explicitly or provide -PreviousNuGetFeed to auto-discover." -ErrorAction Stop
}
If ([System.String]::IsNullOrWhiteSpace($CurrentMajorMinor)) {
    Write-Error "CurrentMajorMinor is required. Specify it explicitly or provide -CurrentNuGetFeed to auto-discover." -ErrorAction Stop
}

# Validate that previous and current versions are different
If ($PreviousMajorMinor -eq $CurrentMajorMinor -and $PreviousPrereleaseLabel -eq $CurrentPrereleaseLabel) {
    $previousDesc = If ($PreviousPrereleaseLabel) { "$PreviousMajorMinor-$PreviousPrereleaseLabel" } Else { "$PreviousMajorMinor GA" }
    Write-Error "Previous and current versions are the same ($previousDesc). Ensure -PreviousNuGetFeed and -CurrentNuGetFeed point to different versions, or specify version parameters explicitly." -ErrorAction Stop
}

# True when comparing GA releases
$IsComparingReleases = ($PreviousMajorMinor -Ne $CurrentMajorMinor) -And ($PreviousReleaseKind -Eq "ga") -And ($CurrentReleaseKind -eq "ga")

## Resolve exclude file paths relative to the script's directory if they are relative paths
If (-not [System.IO.Path]::IsPathRooted($AttributesToExcludeFilePath)) {
    $AttributesToExcludeFilePath = [IO.Path]::Combine($scriptDir, $AttributesToExcludeFilePath)
}
If (-not [System.IO.Path]::IsPathRooted($AssembliesToExcludeFilePath)) {
    $AssembliesToExcludeFilePath = [IO.Path]::Combine($scriptDir, $AssembliesToExcludeFilePath)
}

## Create a temp folder if not provided
If ([System.String]::IsNullOrWhiteSpace($TmpFolder)) {
    $TmpFolder = Join-Path ([System.IO.Path]::GetTempPath()) ([System.IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory -Path $TmpFolder | Out-Null
    Write-Color cyan "Using temp folder: $TmpFolder"
} Else {
    $TmpFolder = [System.IO.Path]::GetFullPath((Resolve-Path $TmpFolder).Path)
}

## Check folders passed as parameters exist
VerifyPathOrExit $CoreRepo
VerifyPathOrExit $TmpFolder

$currentMajorVersion = [int]($CurrentMajorMinor.Split(".")[0])
$transportFeedUrl = "https://pkgs.dev.azure.com/dnceng/public/_packaging/dotnet${currentMajorVersion}-transport/nuget/v3/index.json"
$InstallApiDiffCommand = "dotnet tool install --global Microsoft.DotNet.ApiDiff.Tool --source $transportFeedUrl --prerelease"

if ($InstallApiDiff) {
    Write-Color white "Installing ApiDiff tool..."
    Write-Color yellow $InstallApiDiffCommand
    & dotnet tool install --global Microsoft.DotNet.ApiDiff.Tool --source $transportFeedUrl --prerelease
}

$apiDiffCommand = get-command "apidiff" -ErrorAction SilentlyContinue

if (-Not $apiDiffCommand)
{
     Write-Error "The command apidiff could not be found.  Please first install the tool using the following command: $InstallApiDiffCommand" -ErrorAction Stop
}

$apiDiffExe = $apiDiffCommand.Source

## Create api-diff folder in core repo folder if it doesn't exist

$previewFolderPath = GetPreviewFolderPath -rootFolder $CoreRepo -dotNetVersion $CurrentMajorMinor -releaseKind $CurrentReleaseKind -previewNumberVersion $CurrentPreviewRCNumber -IsComparingReleases $IsComparingReleases
If (-Not (Test-Path -Path $previewFolderPath))
{
    Write-Color white "Creating new diff folder: $previewFolderPath"
    New-Item -ItemType Directory -Path $previewFolderPath
}

## Run the ApiDiff commands

# Example: "10.0-preview2"
$currentDotNetFullName = GetDotNetFullName -IsComparingReleases $IsComparingReleases -dotNetVersion $CurrentMajorMinor -releaseKind $CurrentReleaseKind -previewNumberVersion $CurrentPreviewRCNumber

# Examples: ".NET 10 Preview 1" and ".NET 10 Preview 2"
$previousDotNetFriendlyName = GetDotNetFriendlyName -DotNetVersion $PreviousMajorMinor -releaseKind $PreviousReleaseKind -PreviewNumberVersion $PreviousPreviewRCNumber
$currentDotNetFriendlyName = GetDotNetFriendlyName -DotNetVersion $CurrentMajorMinor -releaseKind $CurrentReleaseKind -PreviewNumberVersion $CurrentPreviewRCNumber

$sdksToProcess = @()
If (-Not $ExcludeNetCore) { $sdksToProcess += "NETCore" }
If (-Not $ExcludeAspNetCore) { $sdksToProcess += "AspNetCore" }
If (-Not $ExcludeWindowsDesktop) { $sdksToProcess += "WindowsDesktop" }

$commonParams = @{
    previewFolderPath = $previewFolderPath
    tmpFolder = $TmpFolder
    previousNuGetFeed = $PreviousNuGetFeed
    currentNuGetFeed = $CurrentNuGetFeed
    apiDiffExe = $apiDiffExe
    currentDotNetFullName = $currentDotNetFullName
    assembliesToExclude = $AssembliesToExcludeFilePath
    attributesToExclude = $AttributesToExcludeFilePath
    previousDotNetFriendlyName = $previousDotNetFriendlyName
    currentDotNetFriendlyName = $currentDotNetFriendlyName
    previousMajorMinor = $PreviousMajorMinor
    previousReleaseKind = $PreviousReleaseKind
    previousPreviewRCNumber = $PreviousPreviewRCNumber
    currentMajorMinor = $CurrentMajorMinor
    currentReleaseKind = $CurrentReleaseKind
    currentPreviewRCNumber = $CurrentPreviewRCNumber
    previousVersion = $PreviousVersion
    currentVersion = $CurrentVersion
}

ForEach ($sdk in $sdksToProcess) {
    ProcessSdk -sdkName $sdk @commonParams
}

CreateReadme -previewFolderPath $previewFolderPath -dotNetFriendlyName $currentDotNetFriendlyName -dotNetFullName $currentDotNetFullName -sdkNames $sdksToProcess

#####################
### End Execution ###
#####################
