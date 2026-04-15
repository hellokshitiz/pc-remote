import asyncio
import json
import socket
import websockets
from pynput.mouse import Controller as MouseController, Button
from pynput.keyboard import Controller as KeyboardController, Key

# Initialize controllers
mouse = MouseController()
keyboard = KeyboardController()

# Map custom strings from the Flutter app to pynput OS Keys
KEY_MAP = {
    'Esc': Key.esc,
    'Tab': Key.tab,
    'Ctrl': Key.ctrl,
    'Alt': Key.alt,
    'Win': Key.cmd,
    'Enter': Key.enter,
    'Space': Key.space,
    'Backspace': Key.backspace,
}

# Map for mouse buttons
MOUSE_BUTTON_MAP = {
    'left': Button.left,
    'right': Button.right,
    'middle': Button.middle,
}

async def handle_client(websocket):
    client_address = websocket.remote_address
    print(f"[+] Client connected from {client_address}")
    
    try:
        async for message in websocket:
            try:
                payload = json.loads(message)
                device = payload.get("device")
                action = payload.get("action")
                data = payload.get("data", {})

                if device == "mouse":
                    if action == "move":
                        dx = data.get("dx", 0)
                        dy = data.get("dy", 0)
                        # Move relative to current position
                        mouse.move(dx, dy)
                        
                    elif action == "click":
                        btn_str = data.get("button", "left")
                        btn = MOUSE_BUTTON_MAP.get(btn_str, Button.left)
                        mouse.click(btn)

                elif device == "keyboard":
                    if action == "tap":
                        key_val = data.get("key")
                        if key_val in KEY_MAP:
                            # It's a special modifier/control key
                            keyboard.tap(KEY_MAP[key_val])
                        elif key_val and len(key_val) == 1:
                            # It's a regular character
                            keyboard.tap(key_val)

            except json.JSONDecodeError:
                print(f"[-] Invalid JSON received: {message}")
            except Exception as e:
                print(f"[-] Error processing payload: {e}")

    except websockets.exceptions.ConnectionClosed as e:
        print(f"[-] Connection closed for {client_address}: {e}")
    finally:
        print(f"[-] Client disconnected: {client_address}")

async def udp_broadcaster():
    """Continuously broadcast presence on UDP port 8766 every 2 seconds."""
    dest_ip = '255.255.255.255'
    dest_port = 8766
    
    # Setup UDP socket for broadcasting
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    
    payload = json.dumps({
        "service": "pc-remote",
        "ws_port": 8765
    }).encode('utf-8')
    
    print(f"[*] Starting UDP broadcaster on {dest_ip}:{dest_port}...")
    
    while True:
        try:
            sock.sendto(payload, (dest_ip, dest_port))
        except Exception as e:
            print(f"[-] Broadcast error: {e}")
            
        await asyncio.sleep(2)

async def main():
    ws_host = "0.0.0.0"
    ws_port = 8765
    
    print(f"[*] Starting WebSocket server on {ws_host}:{ws_port}...")
    server = await websockets.serve(handle_client, ws_host, ws_port)
    
    # Run the websocket server and the UDP broadcaster concurrently
    await asyncio.gather(
        server.wait_closed(),
        udp_broadcaster()
    )

if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n[*] Server shutdown gracefully.")
