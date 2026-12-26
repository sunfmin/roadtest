///|
/// The page's one style: a column a phone holds, in light and in dark.
let style : String =
  #|:root{--ground:#f6f7f5;--sheet:#fff;--ink:#1b211e;--soft:#59635d;--line:#dde2de;--good:#17693f;--good-bg:#e2f1e7;--bad:#a82a1f;--bad-bg:#fbe6e2;--unsure:#7d5300;--unsure-bg:#f9edcf}
  #|@media (prefers-color-scheme:dark){:root{--ground:#121614;--sheet:#1b211e;--ink:#e6ebe7;--soft:#a0aba4;--line:#323a36;--good:#7fd3a2;--good-bg:#173524;--bad:#ff9d90;--bad-bg:#46201b;--unsure:#f0c566;--unsure-bg:#3d2f10}}
  #|*{box-sizing:border-box}
  #|body{margin:0;background:var(--ground);color:var(--ink);font:17px/1.55 -apple-system,BlinkMacSystemFont,"PingFang SC","Segoe UI",sans-serif;-webkit-text-size-adjust:100%;overflow-wrap:anywhere}
  #|main{max-width:680px;margin:0 auto;padding:16px 16px 48px}
  #|header{border-radius:14px;padding:18px 18px 14px}
  #|header.good{background:var(--good-bg)}header.bad{background:var(--bad-bg)}header.unsure{background:var(--unsure-bg)}
  #|header.good h1{color:var(--good)}header.bad h1{color:var(--bad)}header.unsure h1{color:var(--unsure)}
  #|h1{font-size:30px;line-height:1.2;margin:6px 0 10px;text-wrap:balance}
  #|h2{font-size:20px;line-height:1.3;margin:32px 0 10px}
  #|h3{font-size:18px;line-height:1.35;margin:0 0 10px}
  #|p{margin:0 0 10px}
  #|ul,ol{margin:0 0 10px;padding-left:22px}li{margin:3px 0}
  #|.what,.why{color:var(--soft);font-size:14px}.what{margin:0}
  #|article{background:var(--sheet);border:1px solid var(--line);border-radius:14px;padding:16px;margin:0 0 14px}
  #|img{display:block;max-width:100%;max-height:420px;height:auto;margin:0 0 12px;border:1px solid var(--line);border-radius:8px}
  #|img.small{max-height:160px}
  #|dl{margin:0 0 10px}dt{font-weight:600}dd{margin:0 0 10px}
  #|article dt{font-size:14px;color:var(--soft)}
  #|.tag{display:inline-block;background:var(--unsure-bg);color:var(--unsure);border-radius:6px;padding:2px 8px;font-size:14px}
  #|table{width:100%;margin-bottom:12px;border-collapse:collapse;font-variant-numeric:tabular-nums}
  #|th,td{text-align:right;vertical-align:top;padding:10px 0 10px 12px;border-bottom:1px solid var(--line);font-weight:400}
  #|th:first-child{text-align:left;padding-left:0}
  #|td{white-space:nowrap}
  #|thead th{color:var(--soft);font-size:14px}
  #|.mark{color:var(--soft)}.mark,table .why{display:block;font-size:14px;line-height:1.4}
  #|.mark.good{color:var(--good)}.mark.bad{color:var(--bad);font-weight:600}.mark.unsure{color:var(--unsure)}
  #|summary{cursor:pointer;padding:12px 0}
  #|article summary{padding:6px 0;color:var(--soft)}
  #|.part{border-top:1px solid var(--line)}.part:last-child{border-bottom:1px solid var(--line)}
  #|.count{color:var(--soft)}
