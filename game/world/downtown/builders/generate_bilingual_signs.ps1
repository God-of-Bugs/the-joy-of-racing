Add-Type -AssemblyName PresentationCore,PresentationFramework,WindowsBase

$OutDir = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\assets\textures"))
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Make-Brush([string]$HexColor) {
    $c = [System.Windows.Media.ColorConverter]::ConvertFromString($HexColor)
    $b = New-Object System.Windows.Media.SolidColorBrush $c
    $b.Freeze()
    return $b
}

function Draw-Signboard {
    param(
        [string]$FileName,
        [int]$W,
        [int]$H,
        [string]$BgHex,
        [string]$BorderHex,
        [string]$AccentHex,
        [string]$HindiText,
        [string]$EnglishText,
        [string]$SubText,
        [string]$BadgeText,
        [string]$TitleHex = "#F4F6FA",
        [string]$SubHex = "#D2DAE6",
        [double]$HindiSize = 40.0,
        [double]$EngSize = 48.0
    )

    $dv = New-Object System.Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen()

    $bgBrush = Make-Brush $BgHex
    $borderBrush = Make-Brush $BorderHex
    $accentBrush = Make-Brush $AccentHex
    $titleBrush = Make-Brush $TitleHex
    $subBrush = Make-Brush $SubHex

    $dc.DrawRectangle($bgBrush, $null, [System.Windows.Rect]::new(0, 0, $W, $H))
    $dc.DrawRectangle($null, (New-Object System.Windows.Media.Pen $borderBrush, 6), [System.Windows.Rect]::new(8, 8, $W - 16, $H - 16))
    $dc.DrawRectangle($null, (New-Object System.Windows.Media.Pen $accentBrush, 2), [System.Windows.Rect]::new(18, 18, $W - 36, $H - 36))

    # Left badge
    $badgeRect = [System.Windows.Rect]::new(34, 38, 128, $H - 76)
    $dc.DrawRoundedRectangle($borderBrush, $null, $badgeRect, 8, 8)

    $tfBadge = New-Object System.Windows.Media.Typeface(
        (New-Object System.Windows.Media.FontFamily "Segoe UI"),
        [System.Windows.FontStyles]::Normal,
        [System.Windows.FontWeights]::Bold,
        [System.Windows.FontStretches]::Normal
    )
    $ftBadge = New-Object System.Windows.Media.FormattedText(
        $BadgeText,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Windows.FlowDirection]::LeftToRight,
        $tfBadge,
        24.0,
        $bgBrush,
        1.0
    )
    $dc.DrawText($ftBadge, [System.Windows.Point]::new(34 + (128 - $ftBadge.Width) / 2.0, ($H - $ftBadge.Height) / 2.0))

    $tfHindi = New-Object System.Windows.Media.Typeface(
        (New-Object System.Windows.Media.FontFamily "Nirmala UI"),
        [System.Windows.FontStyles]::Normal,
        [System.Windows.FontWeights]::Bold,
        [System.Windows.FontStretches]::Normal
    )
    $tfEng = New-Object System.Windows.Media.Typeface(
        (New-Object System.Windows.Media.FontFamily "Segoe UI"),
        [System.Windows.FontStyles]::Normal,
        [System.Windows.FontWeights]::Bold,
        [System.Windows.FontStretches]::Normal
    )
    $tfSub = New-Object System.Windows.Media.Typeface(
        (New-Object System.Windows.Media.FontFamily "Segoe UI"),
        [System.Windows.FontStyles]::Normal,
        [System.Windows.FontWeights]::SemiBold,
        [System.Windows.FontStretches]::Normal
    )

    $ftHindi = New-Object System.Windows.Media.FormattedText(
        $HindiText,
        [System.Globalization.CultureInfo]::GetCultureInfo("hi-IN"),
        [System.Windows.FlowDirection]::LeftToRight,
        $tfHindi,
        $HindiSize,
        $accentBrush,
        1.0
    )
    $ftEng = New-Object System.Windows.Media.FormattedText(
        $EnglishText,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Windows.FlowDirection]::LeftToRight,
        $tfEng,
        $EngSize,
        $titleBrush,
        1.0
    )
    $ftSub = New-Object System.Windows.Media.FormattedText(
        $SubText,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Windows.FlowDirection]::LeftToRight,
        $tfSub,
        22.0,
        $subBrush,
        1.0
    )

    $textX = 186.0
    $dc.DrawText($ftHindi, [System.Windows.Point]::new($textX, 34.0))
    $dc.DrawText($ftEng, [System.Windows.Point]::new($textX, 94.0))
    $dc.DrawText($ftSub, [System.Windows.Point]::new($textX, 174.0))

    $dc.Close()

    $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($W, $H, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($dv)

    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [System.IO.File]::Open((Join-Path $OutDir $FileName), [System.IO.FileMode]::Create)
    try { $enc.Save($fs) } finally { $fs.Dispose() }
}

function Draw-GantryBoard {
    param([string]$FileName, [string]$BgHex, [string]$BorderHex, [string]$TopHindi, [string]$MidEng, [string]$BotRoute)
    $W = 1024; $H = 256
    $dv = New-Object System.Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen()
    $bg = Make-Brush $BgHex
    $bd = Make-Brush $BorderHex
    $wh = Make-Brush "#F5F7FA"
    $yl = Make-Brush "#F3C644"

    $dc.DrawRectangle($bg, $null, [System.Windows.Rect]::new(0, 0, $W, $H))
    $dc.DrawRectangle($null, (New-Object System.Windows.Media.Pen $bd, 8), [System.Windows.Rect]::new(10, 10, $W - 20, $H - 20))

    $tfH = New-Object System.Windows.Media.Typeface((New-Object System.Windows.Media.FontFamily "Nirmala UI"), [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::Bold, [System.Windows.FontStretches]::Normal)
    $tfE = New-Object System.Windows.Media.Typeface((New-Object System.Windows.Media.FontFamily "Segoe UI"), [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::Bold, [System.Windows.FontStretches]::Normal)

    $ft1 = New-Object System.Windows.Media.FormattedText($TopHindi, [System.Globalization.CultureInfo]::GetCultureInfo("hi-IN"), [System.Windows.FlowDirection]::LeftToRight, $tfH, 42.0, $wh, 1.0)
    $ft2 = New-Object System.Windows.Media.FormattedText($MidEng, [System.Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, $tfE, 50.0, $wh, 1.0)
    $ft3 = New-Object System.Windows.Media.FormattedText($BotRoute, [System.Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, $tfE, 26.0, $yl, 1.0)

    $dc.DrawText($ft1, [System.Windows.Point]::new(($W - $ft1.Width) / 2.0, 28.0))
    $dc.DrawText($ft2, [System.Windows.Point]::new(($W - $ft2.Width) / 2.0, 94.0))
    $dc.DrawText($ft3, [System.Windows.Point]::new(($W - $ft3.Width) / 2.0, 174.0))
    $dc.Close()

    $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($W, $H, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($dv)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [System.IO.File]::Open((Join-Path $OutDir $FileName), [System.IO.FileMode]::Create)
    try { $enc.Save($fs) } finally { $fs.Dispose() }
}

function Draw-RoadSignSquare {
    param([string]$FileName, [string]$BgHex, [string]$BorderHex, [string]$Glyph, [string]$Sub, [string]$TextHex = "#FFFFFF")
    $S = 256
    $dv = New-Object System.Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen()
    $bg = Make-Brush $BgHex
    $bd = Make-Brush $BorderHex
    $tx = Make-Brush $TextHex

    $dc.DrawRectangle($bg, $null, [System.Windows.Rect]::new(0, 0, $S, $S))
    $dc.DrawRectangle($null, (New-Object System.Windows.Media.Pen $bd, 12), [System.Windows.Rect]::new(12, 12, $S - 24, $S - 24))

    $tfB = New-Object System.Windows.Media.Typeface((New-Object System.Windows.Media.FontFamily "Segoe UI"), [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::Bold, [System.Windows.FontStretches]::Normal)
    $tfH = New-Object System.Windows.Media.Typeface((New-Object System.Windows.Media.FontFamily "Nirmala UI"), [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::Bold, [System.Windows.FontStretches]::Normal)

    $ft1 = New-Object System.Windows.Media.FormattedText($Glyph, [System.Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, $tfB, 96.0, $tx, 1.0)
    $ft2 = New-Object System.Windows.Media.FormattedText($Sub, [System.Globalization.CultureInfo]::GetCultureInfo("hi-IN"), [System.Windows.FlowDirection]::LeftToRight, $tfH, 24.0, $tx, 1.0)

    $dc.DrawText($ft1, [System.Windows.Point]::new(($S - $ft1.Width) / 2.0, 32.0))
    $dc.DrawText($ft2, [System.Windows.Point]::new(($S - $ft2.Width) / 2.0, 174.0))
    $dc.Close()

    $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($S, $S, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($dv)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [System.IO.File]::Open((Join-Path $OutDir $FileName), [System.IO.FileMode]::Create)
    try { $enc.Save($fs) } finally { $fs.Dispose() }
}

Write-Output "Rendering bilingual Hindi+English signboards via DirectWrite..."

Draw-Signboard -FileName "sign_surya_motors.png" -W 1024 -H 256 -BgHex "#12161E" -BorderHex "#D89A36" -AccentHex "#EAB558" `
    -HindiText "सूर्या मोटर्स • इलेक्ट्रिक एवं स्पोर्ट्स" -EnglishText "SURYA MOTORS" -SubText "FLAGSHIP SHOWROOM  •  PERFORMANCE & EV STUDIO" -BadgeText "AUTO"

Draw-Signboard -FileName "sign_nayagarh_mall.png" -W 1024 -H 256 -BgHex "#171C24" -BorderHex "#C9A55A" -AccentHex "#E3C37B" `
    -HindiText "नायागढ़ सेंट्रल मॉल" -EnglishText "NAYAGARH CENTRAL" -SubText "SHOPPING COMPLEX  •  MULTIPLEX  •  DINING PLAZA" -BadgeText "MALL"

Draw-Signboard -FileName "sign_surya_tower.png" -W 1024 -H 256 -BgHex "#0F1B2B" -BorderHex "#52A8D8" -AccentHex "#79C5EE" `
    -HindiText "सूर्या वन कॉर्पोरेट टॉवर" -EnglishText "SURYA ONE" -SubText "FINANCIAL CENTRE  •  NAYAGARH DOWNTOWN" -BadgeText "TOWER"

Draw-Signboard -FileName "sign_pragati_bank.png" -W 1024 -H 256 -BgHex "#22131A" -BorderHex "#D4A34C" -AccentHex "#EBC172" `
    -HindiText "प्रगति मेट्रो बैंक" -EnglishText "PRAGATI BANK" -SubText "CORPORATE HEADQUARTERS  •  24x7 DIGITAL ATM" -BadgeText "BANK"

Draw-Signboard -FileName "sign_deccan_cafe.png" -W 1024 -H 256 -BgHex "#241914" -BorderHex "#C97D45" -AccentHex "#E5A46C" `
    -HindiText "डेक्कन रोस्टरी एवं बेकरी" -EnglishText "DECCAN ROASTERY" -SubText "FILTER COFFEE  •  ARTISAN BAKES  •  BISTRO" -BadgeText "CAFE"

Draw-Signboard -FileName "sign_bharat_tech.png" -W 1024 -H 256 -BgHex "#112228" -BorderHex "#3CB49A" -AccentHex "#6AD4BC" `
    -HindiText "भारत टेक हब" -EnglishText "BHARAT TECH HUB" -SubText "SYSTEMS  •  MOBILE FLAGSHIP  •  DIGITAL SERVICES" -BadgeText "TECH"

Draw-Signboard -FileName "sign_sanjeevani.png" -W 1024 -H 256 -BgHex "#E8EFEA" -BorderHex "#1B7A4A" -AccentHex "#1B7A4A" `
    -HindiText "संजीवनी फार्मेसी" -EnglishText "SANJEEVANI 24x7" -SubText "CHEMIST  •  WELLNESS  •  NIGHT PHARMACY" -BadgeText "RX" -TitleHex "#103224" -SubHex "#225842"

Draw-Signboard -FileName "sign_civic_hub.png" -W 1024 -H 256 -BgHex "#262019" -BorderHex "#CFA65A" -AccentHex "#E6C27D" `
    -HindiText "नायागढ़ सिविक एवं मेट्रो हब" -EnglishText "NAYAGARH CIVIC HUB" -SubText "CENTRAL PLAZA  •  METROPOLITAN TRANSIT CONCOURSE" -BadgeText "HUB"

Draw-Signboard -FileName "sign_metro_bus_stop.png" -W 1024 -H 256 -BgHex "#103A6B" -BorderHex "#E9B93B" -AccentHex "#F2CD63" `
    -HindiText "नायागढ़ महानगर बस सेवा" -EnglishText "NAYAGARH CITY BUS" -SubText "DOWNTOWN STOP  •  ROUTES 101  •  204  •  EXPRESS" -BadgeText "BUS"

Draw-Signboard -FileName "sign_auto_stand.png" -W 1024 -H 256 -BgHex "#191B1E" -BorderHex "#E6B428" -AccentHex "#F2C94C" `
    -HindiText "ऑटो रिक्शा स्टैंड" -EnglishText "AUTO RICKSHAW STAND" -SubText "METERED ZONE  •  DOWNTOWN BAY" -BadgeText "AUTO"

Draw-Signboard -FileName "sign_chai_vendor.png" -W 1024 -H 256 -BgHex "#5E1B16" -BorderHex "#E0A84B" -AccentHex "#F2C675" `
    -HindiText "नायागढ़ चाय एवं नाश्ता" -EnglishText "CHAI & STREET SNACKS" -SubText "MASALA CHAI  •  BUN MASKA  •  FRESH SNACKS" -BadgeText "CHAI"

Draw-GantryBoard -FileName "sign_gantry_vikas_marg.png" -BgHex "#0D5432" -BorderHex "#E6ECE8" `
    -TopHindi "विकास मार्ग (उत्तर) ↑   |   सिविक हब  ← →" -MidEng "VIKAS MARG  •  DOWNTOWN" -BotRoute "CIVIC CIRCLE  120m  |  SIDE STREETS  50m"

Draw-GantryBoard -FileName "sign_road_closed.png" -BgHex "#232018" -BorderHex "#E0A422" `
    -TopHindi "आगे मार्ग बंद है  •  निर्माण कार्य" -MidEng "SECTOR EXPANSION AHEAD" -BotRoute "FUTURE NAYAGARH DISTRICT  •  DIVERSION"

Draw-RoadSignSquare -FileName "sign_speed_50.png" -BgHex "#F2F3F0" -BorderHex "#C82828" -Glyph "50" -Sub "गति सीमा • KM/H" -TextHex "#16181C"
Draw-RoadSignSquare -FileName "sign_parking_p.png" -BgHex "#144D96" -BorderHex "#EDF2F7" -Glyph "P" -Sub "पार्किंग • PARKING" -TextHex "#FFFFFF"

Write-Output "All bilingual signs saved to $OutDir"
