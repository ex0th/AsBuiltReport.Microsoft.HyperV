function Get-AbrHvStorageSMB {
    <#
    .SYNOPSIS
        Used by As Built Report to document SMB 3 storage (Hyper-V over SMB) of a cluster or host.
    .DESCRIPTION
        Documents the SMB shares that hold virtual machines or virtual disks, the SMB connections to them
        (dialect, continuous availability, encryption, signing), SMB Multichannel with its channels and
        constraints, and the SMB client network interfaces used for SMB Direct (RDMA).
        InfoLevel 2 adds the link speed of the channels and the SMB bandwidth limits.
        Health checks highlight disabled SMB Multichannel, file servers reached over a single channel, shares
        that are not continuously available, SMB dialects below 3.0 and hosts with RDMA that do not use
        SMB Direct.
        SMB connections are listed as the reporting session sees them; shares without a visible connection
        show '--' and are not rated.
    .NOTES
        Version:        0.1.0
        Author:         Silas Süßmilch
        Twitter:        @AsBuiltReport
        Github:         ex0th
        Credits:        Iain Brighton (@iainbrighton) - PScribo module

    .LINK
        https://github.com/AsBuiltReport/AsBuiltReport.Microsoft.HyperV
    #>
    [CmdletBinding()]
    param (
    )

    begin {
        $LocalizedData = $reportTranslate.GetAbrHvStorageSMB
        Write-PScriboMessage ($LocalizedData.InfoLevel -f $InfoLevel.StorageSMB)
    }

    process {
        try {
            if ($InfoLevel.StorageSMB -ge 1 -and $HvNodeSessions.Count -gt 0 -and @($HvEnvironment.StorageTopology) -contains 'SMB') {
                Write-PScriboMessage ($LocalizedData.Collecting -f $HvObjectName)

                #region Collection
                $SmbData = @(Invoke-HvNodeCommand -FailureMessage $LocalizedData.HostFailed -ScriptBlock {
                        # UNC root (\\server\share) of a path, or nothing for local and CSV paths.
                        $GetRoot = {
                            param ($Path)
                            if ([string]$Path -match '^\\\\([^\\]+)\\([^\\]+)') {
                                [PSCustomObject]@{ Server = $Matches[1].ToLowerInvariant(); Share = $Matches[2] }
                            }
                        }
                        $Usage = @{}
                        $AddUse = {
                            param ($Path, $Kind, $VmName)
                            $Root = & $GetRoot $Path
                            if ($Root) {
                                $Key = '\\{0}\{1}' -f $Root.Server, $Root.Share.ToLowerInvariant()
                                if (-not $Usage.ContainsKey($Key)) {
                                    $Usage[$Key] = [PSCustomObject]@{ Server = $Root.Server; Share = $Root.Share; Vms = @(); Vhds = 0; IsDefault = $false }
                                }
                                if ($Kind -eq 'Vhd') { $Usage[$Key].Vhds++ }
                                if ($Kind -eq 'Default') { $Usage[$Key].IsDefault = $true }
                                if ($VmName -and $Usage[$Key].Vms -notcontains $VmName) { $Usage[$Key].Vms += $VmName }
                            }
                        }
                        if (Get-Command -Name 'Get-VMHost' -ErrorAction SilentlyContinue) {
                            $VMHost = Get-VMHost -ErrorAction SilentlyContinue
                            & $AddUse $VMHost.VirtualHardDiskPath 'Default' $null
                            & $AddUse $VMHost.VirtualMachinePath 'Default' $null
                            foreach ($VM in @(Get-VM -ErrorAction SilentlyContinue)) {
                                & $AddUse $VM.Path 'Config' ([string]$VM.Name)
                                foreach ($Disk in @(Get-VMHardDiskDrive -VM $VM -ErrorAction SilentlyContinue)) {
                                    & $AddUse $Disk.Path 'Vhd' ([string]$VM.Name)
                                }
                            }
                        }

                        $HasSmb = [bool](Get-Command -Name 'Get-SmbConnection' -ErrorAction SilentlyContinue)
                        $ClientConfig = $null
                        if ($HasSmb) {
                            $ClientConfig = Get-SmbClientConfiguration -ErrorAction SilentlyContinue
                        }
                        [PSCustomObject]@{
                            Shares = @($Usage.Values | ForEach-Object {
                                    [PSCustomObject]@{
                                        Server = [string]$_.Server
                                        Share = [string]$_.Share
                                        VmCount = @($_.Vms).Count
                                        VhdCount = [int]$_.Vhds
                                        IsDefault = [string]$_.IsDefault
                                    }
                                })
                            Connections = @($(if ($HasSmb) {
                                        Get-SmbConnection -ErrorAction SilentlyContinue | ForEach-Object {
                                            [PSCustomObject]@{
                                                ServerName = [string]$_.ServerName
                                                ShareName = [string]$_.ShareName
                                                Dialect = [string]$_.Dialect
                                                ContinuouslyAvailable = [string][bool]$_.ContinuouslyAvailable
                                                Encrypted = [string][bool]$_.Encrypted
                                                Signed = [string][bool]$_.Signed
                                            }
                                        }
                                    }))
                            Channels = @($(if ($HasSmb) {
                                        Get-SmbMultichannelConnection -ErrorAction SilentlyContinue | ForEach-Object {
                                            [PSCustomObject]@{
                                                ServerName = [string]$_.ServerName
                                                ClientInterface = [string]$_.ClientInterfaceFriendlyName
                                                ClientIpAddress = [string]$_.ClientIpAddress
                                                ServerIpAddress = [string]$_.ServerIpAddress
                                                ClientRdmaCapable = [string][bool]$_.ClientRdmaCapable
                                                ServerRdmaCapable = [string][bool]$_.ServerRdmaCapable
                                                ClientRssCapable = [string][bool]$_.ClientRSSCapable
                                                Selected = [string][bool]$_.Selected
                                                LinkSpeed = [double]$_.ClientLinkSpeed
                                            }
                                        }
                                    }))
                            Constraints = @($(if ($HasSmb) {
                                        Get-SmbMultichannelConstraint -ErrorAction SilentlyContinue | ForEach-Object {
                                            [PSCustomObject]@{
                                                ServerName = [string]$_.ServerName
                                                Interfaces = [string[]]@($_.InterfaceAlias | ForEach-Object { [string]$_ })
                                            }
                                        }
                                    }))
                            Interfaces = @($(if ($HasSmb) {
                                        Get-SmbClientNetworkInterface -ErrorAction SilentlyContinue | Where-Object { @($_.IpAddresses).Count -gt 0 } | ForEach-Object {
                                            [PSCustomObject]@{
                                                Name = [string]$_.FriendlyName
                                                LinkSpeed = [double]$_.LinkSpeed
                                                RdmaCapable = [string][bool]$_.RdmaCapable
                                                RssCapable = [string][bool]$_.RssCapable
                                                IpAddresses = [string[]]@($_.IpAddresses | ForEach-Object { [string]$_ })
                                            }
                                        }
                                    }))
                            BandwidthLimits = @($(if (Get-Command -Name 'Get-SmbBandwidthLimit' -ErrorAction SilentlyContinue) {
                                        Get-SmbBandwidthLimit -ErrorAction SilentlyContinue | ForEach-Object {
                                            [PSCustomObject]@{ Category = [string]$_.Category; BytesPerSecond = [double]$_.BytesPerSecond }
                                        }
                                    }))
                            MultichannelEnabled = $(if ($ClientConfig) { [string][bool]$ClientConfig.EnableMultiChannel } else { '' })
                            SigningRequired = $(if ($ClientConfig) { [string][bool]$ClientConfig.RequireSecuritySignature } else { '' })
                            RdmaEnabled = @($(if (Get-Command -Name 'Get-NetAdapterRdma' -ErrorAction SilentlyContinue) {
                                        Get-NetAdapterRdma -ErrorAction SilentlyContinue | Where-Object { $_.Enabled }
                                    })).Count
                        }
                    } | Sort-Object -Property NodeName)

                $Findings = @(foreach ($HostItem in $SmbData) {
                        Resolve-HvSmbStorage -SmbData $HostItem | ForEach-Object {
                            $_ | Add-Member -MemberType NoteProperty -Name 'NodeName' -Value $HostItem.NodeName -PassThru
                        }
                    })
                #endregion Collection

                #region Objects
                $Short = { param ($Name) ([string]$Name).Split('.')[0].ToLowerInvariant() }
                $FormatSpeed = {
                    param ($BitsPerSecond)
                    if ([double]$BitsPerSecond -gt 0) {
                        [string]::Format((Get-HvReportCulture), '{0} Gbps', [math]::Round([double]$BitsPerSecond / 1e9, 1))
                    } else {
                        '--'
                    }
                }
                $HostsWithShares = @($SmbData | Where-Object { @($_.Shares | Where-Object { $_ }).Count -gt 0 } | ForEach-Object { $_.NodeName })
                # Hyper-V related connections only: the file servers of the shares that hold virtual machines.
                $ShareServers = @($SmbData | ForEach-Object { @($_.Shares | Where-Object { $_ }) } | ForEach-Object { & $Short $_.Server } | Sort-Object -Unique)

                $ShareObj = @(foreach ($HostItem in $SmbData) {
                        foreach ($Share in @($HostItem.Shares | Where-Object { $_ } | Sort-Object -Property Server, Share)) {
                            $Connection = @($HostItem.Connections | Where-Object {
                                    $_ -and (& $Short $_.ServerName) -eq (& $Short $Share.Server) -and $_.ShareName -eq $Share.Share
                                }) | Select-Object -First 1
                            [PSCustomObject][ordered]@{
                                $LocalizedData.HostName = $HostItem.NodeName
                                $LocalizedData.Share = '\\{0}\{1}' -f $Share.Server, $Share.Share
                                $LocalizedData.VmCount = $Share.VmCount
                                $LocalizedData.VhdCount = $Share.VhdCount
                                $LocalizedData.DefaultPath = ConvertTo-HvDisplayValue ($Share.IsDefault -eq 'True')
                                $LocalizedData.Dialect = $(if ($Connection) { ConvertTo-HvDisplayValue $Connection.Dialect } else { '--' })
                                $LocalizedData.ContinuouslyAvailable = $(if ($Connection) { ConvertTo-HvDisplayValue ($Connection.ContinuouslyAvailable -eq 'True') } else { '--' })
                                $LocalizedData.Encrypted = $(if ($Connection) { ConvertTo-HvDisplayValue ($Connection.Encrypted -eq 'True') } else { '--' })
                                $LocalizedData.Signed = $(if ($Connection) { ConvertTo-HvDisplayValue ($Connection.Signed -eq 'True') } else { '--' })
                            }
                        }
                    })

                $ClientObj = @(foreach ($HostItem in $SmbData) {
                        $InObj = [ordered]@{
                            $LocalizedData.HostName = $HostItem.NodeName
                            $LocalizedData.Multichannel = $(if ($HostItem.MultichannelEnabled) { ConvertTo-HvDisplayValue ($HostItem.MultichannelEnabled -eq 'True') } else { '--' })
                            $LocalizedData.SigningRequired = $(if ($HostItem.SigningRequired) { ConvertTo-HvDisplayValue ($HostItem.SigningRequired -eq 'True') } else { '--' })
                            $LocalizedData.RdmaAdapters = [int]$HostItem.RdmaEnabled
                        }
                        if ($InfoLevel.StorageSMB -ge 2) {
                            $InObj[$LocalizedData.BandwidthLimits] = ConvertTo-HvDisplayValue @($HostItem.BandwidthLimits | Where-Object { $_ } | ForEach-Object {
                                    '{0}: {1} MB/s' -f $_.Category, [math]::Round([double]$_.BytesPerSecond / 1MB, 0)
                                })
                        }
                        [PSCustomObject]$InObj
                    })

                $ChannelObj = @(foreach ($HostItem in $SmbData) {
                        foreach ($Channel in @($HostItem.Channels | Where-Object { $_ -and $ShareServers -contains (& $Short $_.ServerName) } | Sort-Object -Property ServerName, ClientInterface)) {
                            $InObj = [ordered]@{
                                $LocalizedData.HostName = $HostItem.NodeName
                                $LocalizedData.Server = $Channel.ServerName
                                $LocalizedData.ClientInterface = ConvertTo-HvDisplayValue $Channel.ClientInterface
                                $LocalizedData.ClientAddress = ConvertTo-HvDisplayValue $Channel.ClientIpAddress
                                $LocalizedData.ServerAddress = ConvertTo-HvDisplayValue $Channel.ServerIpAddress
                                $LocalizedData.Rdma = ConvertTo-HvDisplayValue ($Channel.ClientRdmaCapable -eq 'True' -and $Channel.ServerRdmaCapable -eq 'True')
                                $LocalizedData.Rss = ConvertTo-HvDisplayValue ($Channel.ClientRssCapable -eq 'True')
                                $LocalizedData.Selected = ConvertTo-HvDisplayValue ($Channel.Selected -eq 'True')
                            }
                            if ($InfoLevel.StorageSMB -ge 2) {
                                $InObj[$LocalizedData.LinkSpeed] = & $FormatSpeed $Channel.LinkSpeed
                            }
                            [PSCustomObject]$InObj
                        }
                    })

                $ConstraintObj = @(foreach ($HostItem in $SmbData) {
                        foreach ($Constraint in @($HostItem.Constraints | Where-Object { $_ } | Sort-Object -Property ServerName)) {
                            [PSCustomObject][ordered]@{
                                $LocalizedData.HostName = $HostItem.NodeName
                                $LocalizedData.Server = $Constraint.ServerName
                                $LocalizedData.Interfaces = ConvertTo-HvDisplayValue $Constraint.Interfaces
                            }
                        }
                    })

                $InterfaceObj = @(foreach ($HostItem in $SmbData) {
                        foreach ($Interface in @($HostItem.Interfaces | Where-Object { $_ } | Sort-Object -Property Name)) {
                            [PSCustomObject][ordered]@{
                                $LocalizedData.HostName = $HostItem.NodeName
                                $LocalizedData.InterfaceName = ConvertTo-HvDisplayValue $Interface.Name
                                $LocalizedData.LinkSpeed = & $FormatSpeed $Interface.LinkSpeed
                                $LocalizedData.RdmaCapable = ConvertTo-HvDisplayValue ($Interface.RdmaCapable -eq 'True')
                                $LocalizedData.RssCapable = ConvertTo-HvDisplayValue ($Interface.RssCapable -eq 'True')
                                $LocalizedData.IpAddresses = ConvertTo-HvDisplayValue $Interface.IpAddresses
                            }
                        }
                    })
                #endregion Objects

                #region Health checks
                $FindingList = {
                    param ([String[]] $CheckNames)
                    (@($Findings | Where-Object { $_.Check -in $CheckNames } | ForEach-Object {
                                if ($_.Object) { '{0} ({1})' -f $_.Object, $_.NodeName } else { $_.NodeName }
                            }) -join ', ')
                }
                $HasFinding = { param ([String[]] $CheckNames) @($Findings | Where-Object { $_.Check -in $CheckNames }).Count -gt 0 }

                $ShowShareCheck = ($Healthcheck.StorageSMB.ContinuousAvailability -and (& $HasFinding 'NotContinuouslyAvailable')) -or
                    ($Healthcheck.StorageSMB.Dialect -and (& $HasFinding 'OldDialect'))
                if ($Healthcheck.StorageSMB.ContinuousAvailability) {
                    foreach ($Finding in @($Findings | Where-Object { $_.Check -eq 'NotContinuouslyAvailable' })) {
                        $ShareObj | Where-Object { $_.$($LocalizedData.HostName) -eq $Finding.NodeName -and $_.$($LocalizedData.Share) -eq $Finding.Object } |
                            Set-Style -Style Warning -Property $LocalizedData.ContinuouslyAvailable
                    }
                }
                if ($Healthcheck.StorageSMB.Dialect) {
                    foreach ($Finding in @($Findings | Where-Object { $_.Check -eq 'OldDialect' })) {
                        $ShareObj | Where-Object { $_.$($LocalizedData.HostName) -eq $Finding.NodeName -and $_.$($LocalizedData.Share) -eq $Finding.Object } |
                            Set-Style -Style Critical -Property $LocalizedData.Dialect
                    }
                }
                $ShowMultichannelCheck = $Healthcheck.StorageSMB.Multichannel -and (& $HasFinding 'MultichannelDisabled', 'SingleChannel')
                if ($ShowMultichannelCheck) {
                    foreach ($Finding in @($Findings | Where-Object { $_.Check -eq 'MultichannelDisabled' })) {
                        $ClientObj | Where-Object { $_.$($LocalizedData.HostName) -eq $Finding.NodeName } |
                            Set-Style -Style Warning -Property $LocalizedData.Multichannel
                    }
                    foreach ($Finding in @($Findings | Where-Object { $_.Check -eq 'SingleChannel' })) {
                        $ChannelObj | Where-Object { $_.$($LocalizedData.HostName) -eq $Finding.NodeName -and (& $Short $_.$($LocalizedData.Server)) -eq $Finding.Object } |
                            Set-Style -Style Warning -Property $LocalizedData.Server
                    }
                }
                $ShowSmbDirectCheck = $Healthcheck.StorageSMB.SmbDirect -and (& $HasFinding 'SmbDirectNotUsed')
                if ($ShowSmbDirectCheck) {
                    foreach ($Finding in @($Findings | Where-Object { $_.Check -eq 'SmbDirectNotUsed' })) {
                        $ChannelObj | Where-Object { $_.$($LocalizedData.HostName) -eq $Finding.NodeName -and (& $Short $_.$($LocalizedData.Server)) -eq $Finding.Object } |
                            Set-Style -Style Warning -Property $LocalizedData.Rdma
                    }
                }
                #endregion Health checks

                Section -Style Heading2 $LocalizedData.Heading {
                    Paragraph ($LocalizedData.ParagraphSummary -f $HvObjectName)
                    BlankLine

                    Section -Style Heading3 $LocalizedData.HeadingShares {
                        if ($ShareObj.Count -eq 0) {
                            Paragraph $LocalizedData.NoShares
                        } else {
                            Paragraph $LocalizedData.ParagraphShares
                            BlankLine
                            $TableParams = @{
                                Name = "$($LocalizedData.TableShares) - $HvObjectName"
                                List = $false
                                ColumnWidths = 14, 24, 8, 9, 9, 8, 12, 8, 8
                            }
                            if ($Report.ShowTableCaptions) {
                                $TableParams['Caption'] = "- $($TableParams.Name)"
                            }
                            $ShareObj | Table @TableParams
                        }
                        if ($ShowShareCheck) {
                            Paragraph $LocalizedData.HealthCheck -Bold -Underline
                            BlankLine
                            if ($Healthcheck.StorageSMB.Dialect -and (& $HasFinding 'OldDialect')) {
                                Write-HvHealthCheck -Area $LocalizedData.Heading -Severity Critical -Finding ($LocalizedData.OldDialectFinding -f (& $FindingList 'OldDialect')) -Recommendation $LocalizedData.OldDialectBP
                            }
                            if ($Healthcheck.StorageSMB.ContinuousAvailability -and (& $HasFinding 'NotContinuouslyAvailable')) {
                                Write-HvHealthCheck -Area $LocalizedData.Heading -Finding ($LocalizedData.NotContinuouslyAvailableFinding -f (& $FindingList 'NotContinuouslyAvailable')) -Recommendation $LocalizedData.NotContinuouslyAvailableBP
                            }
                        }
                    }

                    Section -Style Heading3 $LocalizedData.HeadingMultichannel {
                        $TableParams = @{
                            Name = "$($LocalizedData.TableClient) - $HvObjectName"
                            List = $false
                        }
                        if ($InfoLevel.StorageSMB -ge 2) {
                            $TableParams['ColumnWidths'] = 22, 16, 16, 16, 30
                        } else {
                            $TableParams['ColumnWidths'] = 31, 23, 23, 23
                        }
                        if ($Report.ShowTableCaptions) {
                            $TableParams['Caption'] = "- $($TableParams.Name)"
                        }
                        $ClientObj | Table @TableParams

                        BlankLine
                        if ($ChannelObj.Count -eq 0) {
                            Paragraph $LocalizedData.NoChannels
                        } else {
                            $TableParams = @{
                                Name = "$($LocalizedData.TableChannels) - $HvObjectName"
                                List = $false
                            }
                            if ($InfoLevel.StorageSMB -ge 2) {
                                $TableParams['ColumnWidths'] = 13, 15, 16, 13, 13, 7, 7, 8, 8
                            } else {
                                $TableParams['ColumnWidths'] = 14, 16, 18, 15, 15, 7, 7, 8
                            }
                            if ($Report.ShowTableCaptions) {
                                $TableParams['Caption'] = "- $($TableParams.Name)"
                            }
                            $ChannelObj | Table @TableParams
                        }
                        if ($ConstraintObj.Count -gt 0) {
                            BlankLine
                            $TableParams = @{
                                Name = "$($LocalizedData.TableConstraints) - $HvObjectName"
                                List = $false
                                ColumnWidths = 25, 30, 45
                            }
                            if ($Report.ShowTableCaptions) {
                                $TableParams['Caption'] = "- $($TableParams.Name)"
                            }
                            $ConstraintObj | Table @TableParams
                        }
                        if ($ShowMultichannelCheck) {
                            Paragraph $LocalizedData.HealthCheck -Bold -Underline
                            BlankLine
                            if (& $HasFinding 'MultichannelDisabled') {
                                Write-HvHealthCheck -Area $LocalizedData.Heading -Finding ($LocalizedData.MultichannelDisabledFinding -f (& $FindingList 'MultichannelDisabled')) -Recommendation $LocalizedData.MultichannelDisabledBP
                            }
                            if (& $HasFinding 'SingleChannel') {
                                Write-HvHealthCheck -Area $LocalizedData.Heading -Finding ($LocalizedData.SingleChannelFinding -f (& $FindingList 'SingleChannel')) -Recommendation $LocalizedData.SingleChannelBP
                            }
                        }
                    }

                    Section -Style Heading3 $LocalizedData.HeadingSmbDirect {
                        if ($InterfaceObj.Count -eq 0) {
                            Paragraph $LocalizedData.NoInterfaces
                        } else {
                            Paragraph $LocalizedData.ParagraphSmbDirect
                            BlankLine
                            $TableParams = @{
                                Name = "$($LocalizedData.TableInterfaces) - $HvObjectName"
                                List = $false
                                ColumnWidths = 16, 26, 12, 10, 10, 26
                            }
                            if ($Report.ShowTableCaptions) {
                                $TableParams['Caption'] = "- $($TableParams.Name)"
                            }
                            $InterfaceObj | Table @TableParams
                        }
                        if ($ShowSmbDirectCheck) {
                            Paragraph $LocalizedData.HealthCheck -Bold -Underline
                            BlankLine
                            Write-HvHealthCheck -Area $LocalizedData.Heading -Finding ($LocalizedData.SmbDirectNotUsedFinding -f (& $FindingList 'SmbDirectNotUsed')) -Recommendation $LocalizedData.SmbDirectNotUsedBP
                        }
                    }
                }
                if ($HostsWithShares.Count -eq 0) {
                    Write-PScriboMessage ($LocalizedData.NoSharesMessage -f $HvObjectName)
                }
            }
        } catch {
            Write-PScriboMessage -IsWarning $_.Exception.Message
        }
    }

    end {}
}
