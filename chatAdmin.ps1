<#
.SYNOPSIS
  Moderate the chat: review reports, take a message down, suspend a player.

.DESCRIPTION
  Talks to SRMessage's admin door (/api/admin), which is shut unless the chat
  API has Admin:Key set (the environment variable Admin__Key in a deploy).
  Give this script the same key and the chat's address:

      $env:CHAT_URL = "http://localhost:5100"     # the chat API, no trailing slash
      $env:CHAT_ADMIN_KEY = "<the Admin:Key>"

  The terms promise every report is acted on within 24 hours, so run
  `./chat-admin.ps1 reports` at least daily and clear it:

      ./chat-admin.ps1 reports                     # open reports, oldest first
      ./chat-admin.ps1 delete <messageId>          # take the message down (closes its reports)
      ./chat-admin.ps1 suspend <messageId> 72 "harassment"   # suspend its sender 72 hours (closes its reports)
      ./chat-admin.ps1 dismiss <messageId>         # nothing wrong: close its reports
      ./chat-admin.ps1 suspend-player <playerId> 24 "reason" # suspend a player directly
      ./chat-admin.ps1 reinstate <playerId>        # lift a suspension
#>
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet("reports", "delete", "suspend", "dismiss", "suspend-player", "reinstate")]
    [string]$Action,
    [Parameter(Position = 1)][string]$Id,
    [Parameter(Position = 2)][double]$Hours = 24,
    [Parameter(Position = 3)][string]$Reason = ""
)

$base = $env:CHAT_URL
$key = $env:CHAT_ADMIN_KEY
if (-not $base -or -not $key) { throw "Set CHAT_URL and CHAT_ADMIN_KEY first (see this script's help)." }
$headers = @{ "X-Admin-Key" = $key }
$api = "$($base.TrimEnd('/'))/api/admin"

function Send($method, $path, $body = $null) {
    $request = @{ Method = $method; Uri = "$api/$path"; Headers = $headers }
    if ($null -ne $body) { $request.Body = ($body | ConvertTo-Json); $request.ContentType = "application/json" }
    try {
        Invoke-RestMethod @request
    }
    catch {
        # Said in the server's own words: a bare "(404) Not Found" cannot tell
        # a message that is gone from an admin door that is shut.
        $status = $null; $said = ""
        if ($_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
            try {
                $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
                $said = $reader.ReadToEnd()
            } catch { }
        }
        if ($status -eq 404 -and -not $said) {
            throw "404 from $($request.Uri) with no message: the chat API has no Admin:Key loaded (restart it after writing Secrets.json), or CHAT_URL is not the chat API."
        }
        if ($status) { throw "$status from $($request.Uri): $said" }
        throw
    }
}

if ($Action -ne "reports" -and -not $Id) { throw "$Action needs an id." }

switch ($Action) {
    "reports" {
        $rows = Send GET "reports?limit=100"
        if (-not $rows) { "No open reports."; break }
        $rows | ForEach-Object {
            "[{0}] message {1} in {2}" -f $_.reportedAt, $_.messageId, $_.roomSlug
            "    {0} ({1}) said: {2}" -f $_.senderName, $_.senderId, $_.content
            "    reported by {0} ({1}){2}" -f $_.reporterName, $_.reporterId, $(if ($_.messageDeleted) { " [message already deleted]" } else { "" })
        }
    }
    "delete" { Send POST "messages/$Id/delete" }
    "dismiss" { Send POST "messages/$Id/dismiss" }
    "suspend" { Send POST "messages/$Id/suspend-sender" @{ hours = $Hours; reason = $Reason } }
    "suspend-player" { Send POST "players/$Id/suspend" @{ hours = $Hours; reason = $Reason } }
    "reinstate" { Send POST "players/$Id/reinstate" }
}
