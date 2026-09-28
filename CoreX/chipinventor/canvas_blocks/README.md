# Paste-ready ChipInventor blocks

Each file holds one module whose name is the canvas block name. Open the block on the canvas,
replace its code with the file's contents, then re-export `hdl.v` (save it as `hdl_stage3.v`).

| File | Canvas block | Notes |
|---|---|---|
| `UART.v` | UART (instance parameter `TX_ON_TXDATA_WRITE = 0`) | the Stage 3 UART, TRANSMIT-only |
| `GPIO_PIN_SPLIT.v` | GPIO_PIN_SPLIT | o_C<k> = DATAOUT (to Inout Pin C), o_D<k> = DATADIR (to D) |
| `IMEM_TESTFW.v` | IMEM_TESTFW | organizer's official test firmware, word-identical to their `firmware.txt` |
| `IMEM_FLOOD.v` | IMEM_FLOOD | KelantanFloodLink (406 words, 1.0 s inter-byte timeout) |
| `IMEM_DATA_CENTER.v` | IMEM_DATA_CENTER | RackSentinel (476 words) |

After changing a source file, copy its module here again and rename it to the block name.
