# Testing shot tracking on iPhone

## Start with two sensors

1. On **Start round**, open **Clubs** and choose **Add a club sensor**. Cover the other tags. If a tag is already awake, cover it for 15 seconds before exposing it again.
2. Pick the club and hold its exposed sensor in bright light near the bottom microphone. Keep it still through three readings, spaced at least two seconds apart. If it stops transmitting, cover it and repeat. Save the sensor, then repeat with a different club. Register each phone separately.
3. In **Clubs**, tap **Test**. Uncover one sensor, wait for **Ready** and check the club name. Gently tap the sensor against your palm. Allow two seconds for a result. Open **Last test** to see recent detections. A club name alone means the tag was identified.
4. Mix the clubs in a blind order. Include several wake-ups without tapping, then try a tap with both covered. Record any missed or extra events. Stop the test before starting a round.

The panel keeps up to 60 test events on the phone. Use **Clear test history** to remove them. Closing the panel or backgrounding a test stops it. Bench tests never add shots or strokes to a round.

## Walk one hole

Select the course, allow location and microphone access and start a round. Check the **Listening** badge. Tap it to pause or resume. Start outdoors with the phone exposed, then repeat with it in a pocket and the screen locked. Keep a separate tally for comparison. End the round to stop listening. After an audio interruption, check the badge and restart if paused.

A detection captures the selected hole and estimated impact time. Review the club, save it, change it or reject it. **Later** keeps the event in a local queue for this course, including after relaunch. Use **Round summary → Shot history** to correct or remove confirmed entries, including ones without a map marker. Saved shots inform the suggested score. Verify strokes and putts in **Scorecard**. Use **Round summary → Save & exit** to pause and resume from the start screen. Review pending shots before **End round**. Finished rounds appear in **My game → Rounds** and the next visit starts a fresh card. Older course records migrate to one open round per course. Check that card before continuing.

A shot needs a valid GPS fix no older than 15 seconds, with reported accuracy of 25 m or better and within 2.5 km of the green, to receive a map position. The engine allows up to two seconds of newer GPS data during signal analysis. A missing fix leaves the position blank. Distances use the displacement between consecutive confirmed positions on the same hole in the same session. For the last shot, use the finish control in **Round summary** at the ball’s final location. Without a marked finish the final distance stays blank. GPS error can exceed a short chip or putt.

## Read the evidence

| Event | Interpretation |
| --- | --- |
| Tag hops + impact | An identified tag switched to a repeating higher-frequency pattern near an audible transient. |
| Tag hops only | A repeating post-impact pattern appeared without a matching transient. |
| Tone change + impact | A sustained higher carrier followed a transient. Wake tones can look similar. |
| Putter pattern change | A registered putter changed its repeating code after a transient. |
| Impact only | A nearby transient followed identification. This is displayed only in the Test panel. |

Every round candidate needs confirmation. No acoustic pattern here proves contact with a ball. After a detection the engine waits 1.5 seconds and requires fresh identification. Round review also suppresses another event from the same club on the same hole for 12 seconds. Use **Mark shot** for missed shots, including rapid putts. If the tag never arms, check light, microphone access and input routing. Capture requires a 48 kHz input.

The microphone stream is processed locally. No audio is saved. Optional diagnostic logging writes derived peak measurements to TSV files and can include location. Keep it disabled unless needed and clear clips after analysis.

## Repeatable checks

Run these from the repository root on macOS with Xcode installed.

- `make test` checks the desktop detector, shot gating, GPS filters, distance calculations, serialization and course tools.
- `make replay CSV=../Comparison.csv` checks the two original club recordings and four quiet intervals. This private peak file lacks the audible impact band.
- `make fixtures FIXTURES=/path/to/osstaglab/test/fixtures` replays the [OSSTagLab recordings at the pinned revision](https://github.com/OSSGolf/osstaglab/tree/96395e7bd74160d121d66bbe61f8e4ba920ed217/test/fixtures) through the same FFT and detector. The iron, wedge and putter templates come from separate frame clips. The weak pre-impact putter example is a known miss.
- Run the Yardage UI tests in Simulator. The engine test supplies numerical peaks, opens the Test panel, verifies a pending round event with missing GPS and recovers it after relaunch. Simulator results cannot establish real microphone sensitivity, pocket reliability, GPS accuracy or battery life.
