if (-not $PSScriptRoot) { $PSScriptRoot = Split-Path $MyInvocation.MyCommand.Path -Parent }

# Discard values left over from another project (e.g. by building it in the same terminal or editor), which
# would otherwise test that project instead of this one.
$RepoRoot = (Resolve-Path "$PSScriptRoot/../..").ProviderPath
if ($env:BHProjectPath -and [System.IO.Path]::GetFullPath($env:BHProjectPath).TrimEnd('\', '/') -ne $RepoRoot.TrimEnd('\', '/')) {
    Remove-Item -Path 'env:BHProjectPath', 'env:BHProjectName', 'env:BHModulePath', 'env:BHPSModuleManifest' -ErrorAction 'SilentlyContinue'
}

# Fall back to locally-derived values when not running under the BuildHelpers-driven build (which sets
# these as real environment variables so they survive Pester's Discovery/Run split, unlike plain variables).
if (-not $env:BHProjectPath) { $env:BHProjectPath = (Resolve-Path "$PSScriptRoot/../..").ProviderPath }
if (-not $env:BHProjectName) {
    $env:BHProjectName = (Get-ChildItem -Path $env:BHProjectPath -Filter '*.psd1' -Recurse -Depth 1 |
        Where-Object { $_.BaseName -eq $_.Directory.Name }).BaseName
}
if (-not $env:BHModulePath) { $env:BHModulePath = Join-Path $env:BHProjectPath $env:BHProjectName }
if (-not $env:BHPSModuleManifest) { $env:BHPSModuleManifest = Join-Path $env:BHModulePath "$env:BHProjectName.psd1" }

# Vars
$changelogPath = Join-Path -Path $env:BHProjectPath -Child 'CHANGELOG.md'

Describe 'Module manifest' {
    Context 'Validation' {

        $script:manifest = $null

        It 'Has a valid manifest' {
            {
                $script:manifest = Test-ModuleManifest -Path $env:BHPSModuleManifest -Verbose:$false -ErrorAction 'Stop' -WarningAction 'SilentlyContinue'
            } | Should -Not -Throw
        }

        It 'Has a valid name in the manifest' {
            $script:manifest.Name | Should -Be $env:BHProjectName
        }

        It 'Has a valid root module' {
            $script:manifest.RootModule | Should -Be "$($env:BHProjectName).psm1"
        }

        It 'Has a valid version in the manifest' {
            $script:manifest.Version -as [Version] | Should -Not -BeNullOrEmpty
        }

        It 'Has a valid description' {
            $script:manifest.Description | Should -Not -BeNullOrEmpty
        }

        It 'Has a valid author' {
            $script:manifest.Author | Should -Not -BeNullOrEmpty
        }

        It 'Has a valid guid' {
            {
                [guid]::Parse($script:manifest.Guid)
            } | Should -Not -Throw
        }

        It 'Has a valid copyright' {
            $script:manifest.CopyRight | Should -Not -BeNullOrEmpty
        }

        # Only for DSC modules
        # It 'exports DSC resources' {
        #     $dscResources = ($Manifest.psobject.Properties | Where Name -eq 'ExportedDscResources').Value
        #     @($dscResources).Count | Should -Not -Be 0
        # }

        $script:changelogVersion = $null
        It 'Has a valid version in the changelog' -Skip {
            foreach ($line in (Get-Content $changelogPath)) {
                if ($line -match "^##\s\[(?<Version>(\d+\.){1,3}\d+)\]") {
                    $script:changelogVersion = $matches.Version
                    break
                }
            }
            $script:changelogVersion               | Should -Not -BeNullOrEmpty
            $script:changelogVersion -as [Version] | Should -Not -BeNullOrEmpty
        }

        It 'Has matching changelog and manifest versions' -Skip {
            $script:changelogVersion -as [Version] | Should -Be ( $script:manifest.Version -as [Version] )
        }

        if (Get-Command -Name 'git.exe' -ErrorAction 'SilentlyContinue') {
            $script:tagVersion = $null

            # Skipped as we tag as part of CI build
            It 'Is tagged with a valid version' -skip {
                $thisCommit = git.exe log --decorate --oneline HEAD~1..HEAD

                if ($thisCommit -match 'tag:\s*(\d+(?:\.\d+)*)') {
                    $script:tagVersion = $matches[1]
                }

                $script:tagVersion               | Should -Not -BeNullOrEmpty
                $script:tagVersion -as [Version] | Should -Not -BeNullOrEmpty
            }
        }
    }
}
