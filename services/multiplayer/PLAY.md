# Experimental multiplayer · up to four pilots

Fly the Ugly Stik on Club field with up to three friends. Use matching builds from the same trusted source. One Linux x86-64 computer hosts the room. Each pilot can join from Windows x86-64, an Apple Silicon Mac or Linux x86-64. Keep the `experimental-club` folder next to the executable. On Mac, keep the app, its receipt and both folders together as you install the game. Intel Macs can fly offline.

This is an invitation-only experiment. Long sessions and physical controllers still need testing. All pilots can use the keyboard. The host sees your network address. The host and other pilots receive your airplane’s position, orientation and motion under a pilot number.

## Start the room

On the Linux host, open a terminal in `experimental-club` (or the standalone Club folder). You need Bash and OpenSSL 3. Replace the example with your computer’s private LAN address.

```sh
./openrc-club host 192.168.1.25
```

Leave the terminal open. The host prints four invitation paths. Give each pilot a different folder over a private channel. If you fly too, keep one for yourself. Leave unused invitations on the host. Each folder contains a private key. Never share the parent folder. The host can stop the room with Ctrl+C. A new room needs new invitations.

## Join and fly

1. Start OpenRC, select an airplane on Home and choose **Multiplayer (Experimental)**. The standalone preview opens the lobby directly with `./openrc-club`. Choose **Browse** and select your invitation folder, or paste the printed path into the invitation box. On Mac, put the invitation under your home folder. On Windows, extract it to a regular folder on a local NTFS drive. Avoid network shares, links and junctions. Choose **Keyboard** and **In the air** for a first flight.
2. Choose **Join field**. Everyone starts paused in the same place. Take turns pressing **P**, a few seconds apart. Planes appear as you separate. The numbers above them match the flight status bar. A pilot who rejoins gets a new number.
3. Use **W/S** for throttle, the **arrow keys** for pitch and roll, and **A/D** for yaw. Press **Esc** for the pause menu. **R** restarts your plane paused. Other airplanes cannot damage yours.
4. **F8** leaves the room and holds your plane. Press **P** to continue offline. To rejoin, end the flight and join again while the room is running.

If joining fails, check that the host is still running, you each have a different invitation from this room, and you are on the same private subnet. Never expose the room to the public internet. Delete transferred invitation copies when finished.

## Optional private VPN

On an existing point-to-point VPN with individual addresses in `100.64.0.0/10`, list the host address first, followed by one to three guest computer addresses. Each pilot must separately enter the host address. Confirm addresses with the other pilots before starting. On Linux start the room, then use the command for your pilot in another terminal. Launch the game from its installation folder.

```sh
./experimental-club/openrc-club host 100.75.2.8 100.75.2.9 100.75.2.10 100.75.2.11
OPENRC_CLUB_VPN_PEER=100.75.2.8 ./openrc-simulator.x86_64
```

On Windows use PowerShell in the game folder.

```powershell
$env:OPENRC_CLUB_VPN_PEER = "100.75.2.8"
& ".\OpenRC Simulator.exe"
```

On Mac use Terminal in the folder containing the app.

```sh
OPENRC_CLUB_VPN_PEER=100.75.2.8 "./OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator"
```

The host allows its own address and only the named guests. A VPN invitation alone cannot enable this mode.
