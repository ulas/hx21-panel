import { reactive } from "vue";
import * as ubus from "./ubus";

// Üst başlık + birkaç yerde paylaşılan kısa sistem bilgisi.
export const board = reactive({ hostname: "", model: "", lanip: "" });

export async function loadBoard() {
  try {
    const b = await ubus.call("system", "board", {});
    board.hostname = b.hostname || "";
    board.model = b.model || b.board_name || "";
  } catch {
    /* yoksay */
  }
  try {
    const lan = await ubus.call("network.interface.lan", "status", {});
    const a = (lan["ipv4-address"] || [])[0];
    if (a) board.lanip = a.address;
  } catch {
    /* yoksay */
  }
}
