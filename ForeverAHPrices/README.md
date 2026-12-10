# ForeverAHPrices 0.2.0 (data only)

This folder now only carries the auction-house price data for Forever Price
Notes (AH tab, item tooltips, auto-reply, bag dots, Calc mats).

- `Data.lua`: written by the ahprices helper. Do not replace or edit it. On a
  Mac set up with the helper's live folder it is a symlink; leave it as is.
- `PriceAPI.lua`: `ForeverAHPrices_GetCheapest`, `ForeverAHPrices_GetScanTime`
  (unchanged) and `ForeverAHPrices_GetData` for Price Notes.
- `ForeverAHPricesDB` is still declared so your old settings stay on disk;
  Price Notes copies them once and never writes them.

There is no Core.lua any more. The TOC no longer loads it, so an old Core.lua
left in the folder does nothing; it can be deleted.
