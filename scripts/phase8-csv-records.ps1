# Schema2 producers emit one CSV record per line. A killed writer can leave a
# complete-looking numeric suffix without confirming its final newline.
function Read-Phase8Csv {
 param([Parameter(Mandatory)][string]$LiteralPath,[bool]$Interrupted=$false)
 $text=[IO.File]::ReadAllText([IO.Path]::GetFullPath($LiteralPath))
 $tail=$text.Length-gt 0-and -not $text.EndsWith("`n",[StringComparison]::Ordinal)
 if($tail){
  if(-not $Interrupted){throw 'Completed process left an unterminated CSV record'}
  $boundary=$text.LastIndexOf("`n",[StringComparison]::Ordinal)
  $text=if($boundary-ge 0){$text.Substring(0,$boundary+1)}else{''}
 }
 $rows=@()
 if(-not [string]::IsNullOrWhiteSpace($text)){$rows=@($text|ConvertFrom-Csv)}
 [pscustomobject]@{Rows=@($rows);UnconfirmedTail=$tail}
}
