# Unit tests for the evaluation of SMB 3 storage (Hyper-V over SMB) with synthetic data.
#
# Run from the repository root: Invoke-Pester -Path .\Tests\Resolve-HvSmbStorage.Tests.ps1

BeforeAll {
    . (Join-Path $PSScriptRoot '..\AsBuiltReport.Microsoft.HyperV\Src\Private\Helpers.ps1')

    function New-SmbData {
        param (
            [Object[]] $Connections = @([PSCustomObject]@{ ServerName = 'sofs01.example.com'; ShareName = 'VMs'; Dialect = '3.1.1'; ContinuouslyAvailable = 'True' }),
            [Object[]] $Channels = @(
                [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'True'; Selected = 'True' }
                [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'True'; Selected = 'True' }
            ),
            [String] $MultichannelEnabled = 'True',
            [Int] $RdmaEnabled = 2
        )
        [PSCustomObject]@{
            Shares = @([PSCustomObject]@{ Server = 'sofs01'; Share = 'VMs' })
            Connections = $Connections
            Channels = $Channels
            MultichannelEnabled = $MultichannelEnabled
            RdmaEnabled = $RdmaEnabled
        }
    }
}

Describe 'Resolve-HvSmbStorage' {

    It 'returns nothing for a continuously available share over two RDMA channels' {
        @(Resolve-HvSmbStorage -SmbData (New-SmbData)) | Should -BeNullOrEmpty
    }

    It 'returns nothing for a host without SMB shares' {
        $Data = New-SmbData -MultichannelEnabled 'False'
        $Data.Shares = @()
        @(Resolve-HvSmbStorage -SmbData $Data) | Should -BeNullOrEmpty
    }

    It 'flags a disabled SMB Multichannel' {
        $Result = @(Resolve-HvSmbStorage -SmbData (New-SmbData -MultichannelEnabled 'False'))
        $Result.Check | Should -Contain 'MultichannelDisabled'
        $Result.Check | Should -Not -Contain 'SingleChannel'
    }

    It 'flags a file server reached over a single channel' {
        $Channels = @([PSCustomObject]@{ ServerName = 'sofs01.example.com'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'True'; Selected = 'True' })
        $Result = @(Resolve-HvSmbStorage -SmbData (New-SmbData -Channels $Channels))
        $Result.Check | Should -Be @('SingleChannel')
        $Result[0].Object | Should -Be 'sofs01'
    }

    It 'ignores channels that are not selected' {
        $Channels = @(
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'True'; Selected = 'True' }
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'False'; ServerRdmaCapable = 'False'; Selected = 'False' }
        )
        @(Resolve-HvSmbStorage -SmbData (New-SmbData -Channels $Channels)).Check | Should -Be @('SingleChannel')
    }

    It 'does not rate servers without visible channels' {
        @(Resolve-HvSmbStorage -SmbData (New-SmbData -Channels @())) | Should -BeNullOrEmpty
    }

    It 'flags a share that is not continuously available' {
        $Connections = @([PSCustomObject]@{ ServerName = 'sofs01'; ShareName = 'VMs'; Dialect = '3.1.1'; ContinuouslyAvailable = 'False' })
        $Result = @(Resolve-HvSmbStorage -SmbData (New-SmbData -Connections $Connections))
        $Result.Check | Should -Be @('NotContinuouslyAvailable')
        $Result[0].Object | Should -Be '\\sofs01\VMs'
    }

    It 'flags an SMB dialect below 3.0 as critical' {
        $Connections = @([PSCustomObject]@{ ServerName = 'sofs01'; ShareName = 'VMs'; Dialect = '2.1'; ContinuouslyAvailable = 'False' })
        $Result = @(Resolve-HvSmbStorage -SmbData (New-SmbData -Connections $Connections))
        $Result.Check | Should -Be @('OldDialect')
        $Result[0].Severity | Should -Be 'Critical'
    }

    It 'does not rate shares without a visible connection' {
        @(Resolve-HvSmbStorage -SmbData (New-SmbData -Connections @())) | Should -BeNullOrEmpty
    }

    It 'flags a host with RDMA enabled but without RDMA channel' {
        $Channels = @(
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'False'; Selected = 'True' }
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'True'; ServerRdmaCapable = 'False'; Selected = 'True' }
        )
        @(Resolve-HvSmbStorage -SmbData (New-SmbData -Channels $Channels)).Check | Should -Be @('SmbDirectNotUsed')
    }

    It 'does not expect SMB Direct on a host without RDMA' {
        $Channels = @(
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'False'; ServerRdmaCapable = 'False'; Selected = 'True' }
            [PSCustomObject]@{ ServerName = 'sofs01'; ClientRdmaCapable = 'False'; ServerRdmaCapable = 'False'; Selected = 'True' }
        )
        @(Resolve-HvSmbStorage -SmbData (New-SmbData -Channels $Channels -RdmaEnabled 0)) | Should -BeNullOrEmpty
    }
}
