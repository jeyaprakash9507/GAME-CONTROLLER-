$shell = New-Object -ComObject Shell.Application
$desktop = $shell.NameSpace(0)

# Traverse down from This PC (17)
$myComputer = $shell.NameSpace(17)
$device = $myComputer.Items() | Where-Object { $_.Name -match "Redmi Note 11T 5G" }
if ($device) {
    $deviceFolder = $shell.NameSpace($device.Path)
    $internalStorage = $deviceFolder.Items() | Where-Object { $_.Name -match "Internal shared storage" }
    if ($internalStorage) {
        $storageFolder = $shell.NameSpace($internalStorage.Path)
        if ($storageFolder) {
            $downloadFolder = $storageFolder.Items() | Where-Object { $_.Name -match "Download" }
            if ($downloadFolder) {
                $shellDest = $shell.NameSpace($downloadFolder.Path)
                $shellDest.CopyHere("C:\Game Controller\client_v4\build\app\outputs\flutter-apk\app-release.apk", 16)
                Write-Host "Success"
            }
        }
    }
}
