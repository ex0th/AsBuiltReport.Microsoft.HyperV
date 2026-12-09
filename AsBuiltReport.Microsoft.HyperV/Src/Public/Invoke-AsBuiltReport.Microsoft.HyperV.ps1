function Invoke-AsBuiltReport.Microsoft.HyperV {
    <#
    .SYNOPSIS
        PowerShell script to document the configuration of Microsoft Hyper-V hosts and failover clusters in Word/HTML/Text formats
    .DESCRIPTION
        Documents the configuration of Microsoft Hyper-V hosts and failover clusters in Word/HTML/Text formats using PScribo.
        A target can be a failover cluster name, any cluster node or a standalone Hyper-V host (FQDN).
        Cluster nodes are discovered automatically and every cluster is documented once.
    .NOTES
        Version:        0.1.0
        Author:         Silas Süßmilch
        Twitter:        @AsBuiltReport
        Github:         ex0th
        Credits:        Iain Brighton (@iainbrighton) - PScribo module

    .EXAMPLE
        PS C:\> New-AsBuiltReport -Report Microsoft.HyperV -Target 'cluster01.example.com' -Credential $Credential -Format Html,Word -OutputFolderPath 'C:\Reports'

    .EXAMPLE
        PS C:\> New-AsBuiltReport -Report Microsoft.HyperV -Target 'cluster01.example.com' -UseInteractiveAuth -Format Html,Word -OutputFolderPath 'C:\Reports'

        Uses the account of the current session (Kerberos) instead of a credential.

    .LINK
        https://github.com/AsBuiltReport/AsBuiltReport.Microsoft.HyperV
    #>

    # Target and Credential are the parameters of the AsBuiltReport template.
    # New-AsBuiltReport -UseInteractiveAuth passes UseInteractiveAuth instead of a credential:
    # the sessions then use the account of the current session (Kerberos, no password needed).
    [CmdletBinding()]
    param (
        [String[]] $Target,
        [PSCredential] $Credential,
        [Switch] $UseInteractiveAuth
    )

    # Display report module information using Core function
    Write-ReportModuleInfo -ModuleName 'Microsoft.HyperV'

    # Import Report Configuration
    $script:Report = $ReportConfig.Report
    $script:InfoLevel = $ReportConfig.InfoLevel
    $script:Options = $ReportConfig.Options
    $LocalizedData = $reportTranslate.InvokeAsBuiltReportMicrosoftHyperV

    # Used to set values to TitleCase where required
    $script:TextInfo = (Get-Culture).TextInfo

    # Same connection settings for the target and for every discovered node
    $ConnectParams = @{
        Authentication = $(if ($Options.WinRMAuthentication) { [string]$Options.WinRMAuthentication } else { 'Negotiate' })
        UseSSL = [bool]$Options.WinRMUseSSL
        Port = [int]$Options.WinRMPort
    }
    if ($Credential) {
        $ConnectParams['Credential'] = $Credential
    } else {
        # Without a credential, an explicit Negotiate makes the WinRM client demand TrustedHosts or
        # AllowImplicitCredsForNegotiate, even for domain members. Default lets WinRM use Kerberos for the
        # current identity, so no client setting has to be changed.
        if ($ConnectParams['Authentication'] -eq 'Negotiate') {
            $ConnectParams['Authentication'] = 'Default'
        }
        if ($UseInteractiveAuth) {
            Write-PScriboMessage ($LocalizedData.CurrentUser -f [System.Security.Principal.WindowsIdentity]::GetCurrent().Name)
        }
    }
    $StorageTopology = @($Options.StorageTopology | Where-Object { $_ })
    if ($StorageTopology.Count -eq 0) {
        $StorageTopology = @('Auto')
    }

    # Several nodes of one cluster may be passed as targets; the cluster is documented once.
    $DocumentedClusters = New-Object -TypeName System.Collections.Generic.List[String]

    #region foreach loop
    foreach ($System in $Target) {

        # Kerberos needs a DNS name, and node FQDNs are derived from the cluster DNS domain.
        if ($System -match '^\d{1,3}(\.\d{1,3}){3}$' -or $System -notmatch '\.') {
            throw ($LocalizedData.FqdnRequired -f $System)
        }

        $TargetSession = $null
        $script:HvClusterSession = $null
        $script:HvNodeSessions = [ordered]@{}
        $script:HvNodeFacts = @()
        $script:HvEnvironment = $null
        $script:HvObjectName = $null
        # Health check findings of this target, listed in the Health Check Summary.
        $script:HvHealthFindings = New-Object -TypeName System.Collections.Generic.List[Object]

        try {
            Write-PScriboMessage ($LocalizedData.Connecting -f $System)
            $TargetSession = Connect-HvNode -ComputerName $System @ConnectParams

            #region Discovery
            $ClusterFact = Get-HvClusterFact -Session $TargetSession
            if ($ClusterFact.IsCluster) {
                $ClusterFqdn = ('{0}.{1}' -f $ClusterFact.Name, $ClusterFact.Domain).ToLowerInvariant()
                if ($DocumentedClusters.Contains($ClusterFqdn)) {
                    Write-PScriboMessage ($LocalizedData.ClusterAlreadyDocumented -f $System, $ClusterFqdn)
                    continue
                }
                $DocumentedClusters.Add($ClusterFqdn)
                $SectionName = $ClusterFqdn
                $script:HvObjectName = [string]$ClusterFact.Name
                $script:HvClusterSession = $TargetSession
                # Node names are taken from the cluster, so every section spells them the same way.
                $NodeTargets = @($ClusterFact.Nodes | ForEach-Object {
                        [PSCustomObject]@{
                            Name = [string]$_.Name
                            Fqdn = ('{0}.{1}' -f $_.Name, $ClusterFact.Domain).ToLowerInvariant()
                        }
                    })
                Write-PScriboMessage ($LocalizedData.ClusterFound -f $ClusterFqdn, $NodeTargets.Count)
            } else {
                $SectionName = $System.ToLowerInvariant()
                $script:HvObjectName = $System.Split('.')[0].ToUpperInvariant()
                $NodeTargets = @([PSCustomObject]@{ Name = $HvObjectName; Fqdn = $SectionName })
                Write-PScriboMessage ($LocalizedData.StandaloneFound -f $System)
            }

            # One session per host. Connecting to each node directly avoids the Kerberos double hop.
            $NodeFacts = foreach ($NodeTarget in $NodeTargets) {
                try {
                    if ($ClusterFact.IsCluster) {
                        $NodeSession = Connect-HvNode -ComputerName $NodeTarget.Fqdn @ConnectParams
                    } else {
                        $NodeSession = $TargetSession
                    }
                    $script:HvNodeSessions[$NodeTarget.Fqdn] = $NodeSession
                    $NodeFact = Get-HvNodeFact -Session $NodeSession
                    $NodeFact.ComputerName = $NodeTarget.Name
                    $NodeFact
                } catch {
                    Write-PScriboMessage -IsWarning ($LocalizedData.NodeUnreachable -f $NodeTarget.Fqdn, $_.Exception.Message)
                    [PSCustomObject]@{
                        ComputerName = $NodeTarget.Name
                        Reachable = $false
                    }
                }
            }
            # Sections reuse the node facts instead of querying the hosts again.
            $script:HvNodeFacts = @($NodeFacts | Where-Object { $_ })
            # Individual probes that failed are reported, but do not stop the report.
            foreach ($ProbeError in @($ClusterFact.Errors | Where-Object { $_ })) {
                Write-PScriboMessage -IsWarning ($LocalizedData.ProbeFailed -f $SectionName, $ProbeError)
            }
            foreach ($NodeFact in @($NodeFacts | Where-Object { $_.Errors })) {
                foreach ($ProbeError in @($NodeFact.Errors)) {
                    Write-PScriboMessage -IsWarning ($LocalizedData.ProbeFailed -f $NodeFact.ComputerName, $ProbeError)
                }
            }

            $script:HvEnvironment = Resolve-HvEnvironmentType -ClusterFact $ClusterFact -NodeFact $HvNodeFacts -StorageTopology $StorageTopology
            Write-PScriboMessage ($LocalizedData.EnvironmentDetected -f $SectionName, $HvEnvironment.EnvironmentType, ($HvEnvironment.StorageTopology -join ', '), $HvEnvironment.DetectionMode)
            #endregion Discovery

            #region Report Sections
            Section -Style Heading1 $SectionName {
                Paragraph ($LocalizedData.ParagraphTarget -f $SectionName)
                BlankLine

                # Detected environment type, storage topology and the evidence behind it
                Get-AbrHvEnvironmentType

                if ($HvEnvironment.IsCluster) {
                    # Cluster configuration and node summary
                    Get-AbrHvClusterOverview
                    # Quorum model, witness and node votes
                    Get-AbrHvClusterQuorum
                    # Cluster networks, their use for live migration and the node interfaces
                    Get-AbrHvClusterNetwork
                    # Clustered roles with owner, priority and failover settings
                    Get-AbrHvClusterRole
                    # Cluster Shared Volumes with I/O mode and free space
                    Get-AbrHvClusterSharedVolume
                    # Cluster-Aware Updating role and last updating run
                    Get-AbrHvClusterAwareUpdating
                }

                # Live migration settings of the cluster and of every host (also for standalone hosts)
                Get-AbrHvLiveMigration

                # Hyper-V specific host settings (scheduler, platform security, VM versions)
                Get-AbrHvHost
                # Virtual switches (SET), host vNICs, physical adapters, RDMA and DCB
                Get-AbrHvNetworking

                # Storage Spaces Direct (only when S2D was detected)
                Get-AbrHvStorageS2D
                # Shared block storage: iSCSI, Fibre Channel, MPIO, cluster disks (only for these topologies)
                Get-AbrHvStorage3Tier
                # SMB 3 storage: shares used by virtual machines, SMB Multichannel and SMB Direct (only for SMB)
                Get-AbrHvStorageSMB

                # Node-to-node comparison (clusters with two or more reachable nodes)
                Get-AbrHvConsistency

                # Optional virtual machine inventory (InfoLevel 0 by default)
                Get-AbrHvVirtualMachine

                # Every health check finding of the sections above as one table (health checks enabled only)
                Get-AbrHvHealthCheckSummary

            }
            #endregion Report Sections
        } catch {
            $FailedMessage = ($LocalizedData.TargetFailed -f $System, $_.Exception.Message)
            Write-PScriboMessage -IsWarning $FailedMessage
            # Name the reason in the report as well, so a failed target does not result in an empty document.
            Section -Style Heading1 $System.ToLowerInvariant() {
                Paragraph $FailedMessage
            }
        } finally {
            $OpenSessions = @(@($TargetSession) + @($script:HvNodeSessions.Values) | Where-Object { $_ } | Sort-Object -Property Id -Unique)
            foreach ($OpenSession in $OpenSessions) {
                Remove-PSSession -Session $OpenSession -ErrorAction SilentlyContinue
            }
        }
    }
    #endregion foreach loop
}
