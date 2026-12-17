# Saves a screenshot of the primary screen as <name>.png (for the artifact
# of the test results, to check the runner's desktop visually).
param([string]$name)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$bmp.Save("$name.png", [System.Drawing.Imaging.ImageFormat]::Png)
"screenshot $name.png ($($b.Width)x$($b.Height))"
