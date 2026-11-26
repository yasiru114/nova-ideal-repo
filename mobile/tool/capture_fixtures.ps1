# Captures real API responses into test/fixtures so the model tests parse
# exactly what the backend sends.
#
#   powershell -File tool\capture_fixtures.ps1
#   powershell -File tool\capture_fixtures.ps1 -BaseUrl http://192.168.1.20:8085
#   powershell -File tool\capture_fixtures.ps1 -Set driver     (or: parent)
#
# Only GET requests are made with the demo accounts (the backend is shared).
# The one POST is the help assistant, which stores nothing, and it is made
# with a freshly registered parent rather than a demo account.
# The sign-in token is replaced before the file is written.
param(
    [string]$BaseUrl = 'http://localhost:8085',
    [ValidateSet('all', 'parent', 'driver')][string]$Set = 'all'
)

$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '..\test\fixtures'
New-Item -ItemType Directory -Force $out | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Save($name, $text) {
    [System.IO.File]::WriteAllText((Join-Path $out $name), $text, $utf8)
    Write-Host "saved $name"
}

function Post($path, $body) {
    (Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl$path" -Method Post `
        -ContentType 'application/json' -Body ($body | ConvertTo-Json) -Headers $script:headers).Content
}

function SignIn($identifier, $password) {
    $script:headers = @{}
    $text = Post '/api/auth/login' @{ identifier = $identifier; password = $password }
    $token = ($text | ConvertFrom-Json).token
    $script:headers = @{ Authorization = "Bearer $token" }
    return $text.Replace($token, 'FIXTURE.TOKEN')
}

function Get($path) {
    (Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl$path" -Headers $script:headers).Content
}

function ErrorBody($method, $path, $body) {
    try {
        Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl$path" -Method $method `
            -ContentType 'application/json' -Body $body | Out-Null
        throw "Expected $path to fail"
    } catch [System.Net.WebException] {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        return $reader.ReadToEnd()
    }
}

if ($Set -ne 'parent') {
    # Verified driver with students, a pending request and today's trips.
    $month = (Get-Date).ToUniversalTime().AddMinutes(330).ToString('yyyy-MM')
    Save 'driver_login.json' (SignIn '+94712345001' 'Driver@123')
    Save 'driver_profile.json' (Get '/api/driver/profile')
    Save 'driver_documents.json' (Get '/api/driver/documents')
    Save 'driver_requests.json' (Get '/api/driver/requests')
    Save 'driver_students.json' (Get '/api/driver/students')
    Save 'driver_routes.json' (Get '/api/driver/routes')
    Save 'driver_earnings.json' (Get "/api/driver/earnings?month=$month")
    Save 'driver_ratings.json' (Get '/api/driver/ratings')
    Save 'driver_notifications.json' (Get '/api/notifications')
    # The first call of the day creates today's trips; it changes nothing else.
    $today = Get '/api/driver/trips/today'
    Save 'driver_trips_today.json' $today
    foreach ($trip in ($today | ConvertFrom-Json)) {
        $name = 'driver_trip_' + $trip.tripType.ToLower() + '.json'
        Save $name (Get "/api/driver/trips/$($trip.id)")
    }

    # The other states a driver account can be in.
    SignIn '+94712345003' 'Driver@123' | Out-Null
    Save 'driver_profile_under_review.json' (Get '/api/driver/profile')
    Save 'driver_documents_under_review.json' (Get '/api/driver/documents')
    SignIn '+94712345005' 'Driver@123' | Out-Null
    Save 'driver_profile_suspended.json' (Get '/api/driver/profile')
    SignIn '+94712345006' 'Driver@123' | Out-Null
    Save 'driver_profile_no_documents.json' (Get '/api/driver/profile')
    Save 'driver_documents_incomplete.json' (Get '/api/driver/documents')
}
if ($Set -eq 'driver') { return }

# Parent with two children who both have a driver.
Save 'login.json' (SignIn '+94771234567' 'Parent@123')
Save 'me.json' (Get '/api/auth/me')
Save 'schools.json' (Get '/api/schools')
Save 'settings.json' (Get '/api/settings')
Save 'students.json' (Get '/api/parent/students')
Save 'student_detail.json' (Get '/api/parent/students/1')
Save 'tracking_scheduled.json' (Get '/api/parent/students/1/tracking')
Save 'attendance_month.json' (Get '/api/parent/students/1/attendance?month=2026-11')
Save 'drivers_nearest.json' (Get '/api/parent/drivers?studentId=1&sort=NEAREST')
Save 'driver_public.json' (Get '/api/parent/drivers/1?studentId=1')
Save 'invoices.json' (Get '/api/parent/invoices')
Save 'payment_options.json' (Get '/api/parent/payment-options')
Save 'payments.json' (Get '/api/parent/payments')
Save 'receipt.json' (Get '/api/parent/payments/2/receipt')
Save 'notifications.json' (Get '/api/notifications')
Save 'unread_count.json' (Get '/api/notifications/unread-count')
Save 'tickets.json' (Get '/api/support/tickets')

# Parent whose child is still waiting for a seat.
SignIn '+94771234570' 'Parent@123' | Out-Null
Save 'requests_pending.json' (Get '/api/parent/requests')
Save 'tracking_no_driver.json' (Get '/api/parent/students/5/tracking')

# Parent with an overdue invoice.
SignIn '+94771234568' 'Parent@123' | Out-Null
Save 'invoices_overdue.json' (Get '/api/parent/invoices')

# Error bodies.
Save 'error_validation.json' (ErrorBody 'Post' '/api/auth/register' `
    '{"role":"PARENT","fullName":"","phone":"12","password":"short"}')
Save 'error_unauthorized.json' (ErrorBody 'Post' '/api/auth/login' `
    '{"identifier":"+94700000999","password":"Nope12345"}')

# Help assistant reply, asked by a brand-new parent so no demo account writes.
$script:headers = @{}
$phone = '+9476' + (Get-Random -Minimum 1000000 -Maximum 9999999)
$registered = Post '/api/auth/register' @{
    role = 'PARENT'; fullName = 'Fixture Parent'; phone = $phone; password = 'Fixture123'
}
$script:headers = @{ Authorization = 'Bearer ' + ($registered | ConvertFrom-Json).token }
Write-Host "registered the parent $phone to ask the assistant"
Save 'chat_reply.json' (Post '/api/support/chat' @{ message = 'I want to change driver' })
