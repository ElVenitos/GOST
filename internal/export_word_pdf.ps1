param(
    [Parameter(Mandatory = $true)][string]$Docx,
    [Parameter(Mandatory = $true)][string]$Pdf
)

# Word COM: update fields (fills the TABLE OF CONTENTS, clears the field "dirty"
# flag - Word will no longer ask "Update fields?" when the report is opened),
# re-save the DOCX and export PDF (format 17 = wdFormatPDF).
# Called from build_gost.ps1 as a separate process with a timeout.
$ErrorActionPreference = 'Stop'

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
$doc = $null
try {
    $doc = $word.Documents.Open($Docx)
    $doc.Fields.Update() | Out-Null
    $doc.Save()
    $doc.SaveAs2($Pdf, 17) | Out-Null
    $doc.Close($false)
    $doc = $null
}
finally {
    if ($doc) { try { $doc.Close($false) } catch { } }
    try { $word.Quit() } catch { }
}