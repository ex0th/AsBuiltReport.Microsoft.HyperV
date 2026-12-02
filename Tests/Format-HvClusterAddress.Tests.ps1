# Unit tests for the formatting of the cluster name IP addresses. All data is synthetic (TEST-NET, documentation prefix).
#
# Run from the repository root: Invoke-Pester -Path .\Tests\Format-HvClusterAddress.Tests.ps1

BeforeAll {
    . (Join-Path $PSScriptRoot '..\AsBuiltReport.Microsoft.HyperV\Src\Private\Helpers.ps1')
}

Describe 'Format-HvClusterAddress' {

    It 'adds the prefix length of an IPv4 subnet mask' {
        $Address = [PSCustomObject]@{ Address = '192.0.2.10'; SubnetMask = '255.255.255.0'; EnableDhcp = $false; Online = $true }
        Format-HvClusterAddress -Address $Address | Should -Be '192.0.2.10/24'
    }

    It 'uses the prefix length of an IPv6 address' {
        $Address = [PSCustomObject]@{ Address = '2001:db8::10'; PrefixLength = '64'; Online = $true }
        Format-HvClusterAddress -Address $Address | Should -Be '2001:db8::10/64'
    }

    It 'returns one entry per address, for example for a multi-subnet cluster' {
        $Addresses = @(
            [PSCustomObject]@{ Address = '192.0.2.10'; SubnetMask = '255.255.255.0'; Online = $true }
            [PSCustomObject]@{ Address = '198.51.100.10'; SubnetMask = '255.255.255.128'; Online = $true }
        )
        Format-HvClusterAddress -Address $Addresses | Should -Be @('192.0.2.10/24', '198.51.100.10/25')
    }

    It 'marks DHCP addresses with the given label' {
        $Address = [PSCustomObject]@{ Address = '192.0.2.11'; SubnetMask = '255.255.255.0'; EnableDhcp = $true; Online = $true }
        Format-HvClusterAddress -Address $Address -DhcpLabel 'DHCP' | Should -Be '192.0.2.11/24 (DHCP)'
    }

    It 'shows the state of an address that is not online' {
        $Address = [PSCustomObject]@{ Address = '198.51.100.10'; SubnetMask = '255.255.255.0'; Online = $false; StateLabel = 'Offline' }
        Format-HvClusterAddress -Address $Address | Should -Be '198.51.100.10/24 (Offline)'
    }

    It 'shows the address without prefix when the mask is missing or invalid' {
        $Address = [PSCustomObject]@{ Address = '192.0.2.12'; SubnetMask = ''; Online = $true }
        Format-HvClusterAddress -Address $Address | Should -Be '192.0.2.12'
    }

    It 'skips resources without an address' {
        $Addresses = @(
            [PSCustomObject]@{ Address = ''; EnableDhcp = $true; Online = $false; StateLabel = 'Failed' }
            [PSCustomObject]@{ Address = '0.0.0.0'; SubnetMask = '0.0.0.0'; Online = $false }
            [PSCustomObject]@{ Address = 'not-an-address'; Online = $true }
        )
        Format-HvClusterAddress -Address $Addresses | Should -BeNullOrEmpty
    }

    It 'returns nothing without input' {
        Format-HvClusterAddress -Address @() | Should -BeNullOrEmpty
    }
}
