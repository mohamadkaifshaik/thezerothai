# Messages P3.4: how large a group can be

**64 people.** That is what the encryption takes when everyone has 5 devices, the most an account can have. 128 people would need a different way to send the group's tree.

## Measured

`cargo run --release --example group_sizes` in `crypto/`, on the cloud machine of the other measurements (compiled, not on a phone):

| Devices in the group | Welcome | Own key update | Group on the device | Join | Send | Read | Key update |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 32 | 9.6 KiB | 3.0 KiB | 37 KiB | 109 ms | 0.8 ms | 4.0 ms | 4 ms |
| 64 | 13.3 KiB | 5.6 KiB | 90 KiB | 186 ms | 1.2 ms | 3.5 ms | 5 ms |
| 128 | 26.5 KiB | 10.8 KiB | 195 KiB | 375 ms | 2.4 ms | 4.1 ms | 12 ms |
| 256 | 47.1 KiB | 21.1 KiB | 502 KiB | 752 ms | 6.4 ms | 5.2 ms | 22 ms |
| 320 | **60.2 KiB** | 26.2 KiB | 634 KiB | 932 ms | 8.3 ms | 8.7 ms | 49 ms |

The limit is the welcome: a device and the server take at most 64 KiB, and it holds the whole tree. 32, 64 and 128 people with the usual one or two devices each are 32 to 256 devices; 64 people with five each are 320 and just fit, 128 people with five are 640 and do not.

The group on the device is written again with every message. A phone is several times slower than this machine, so joining the largest group may take a few seconds there. That is not measured.

## What had to change, also for groups of 32

- **A group could not be made when its people had more than 50 devices together** (31 people with two each): the server refused the commit. Now the first commit welcomes one device of everyone and as many more as fit, and the next ones add the rest. If the app is stopped in between, the others are added by a device of their owner.
- **An encrypted group of more than about 20 people met the limit of 20 key claims a minute** halfway. It is 70 now. The limits that protect people from having their keys used up are the daily ones, 300 a day and 20 a day for one person; they stay.
- Up to four people's keys are claimed at the same time.

## The server, with 64 people

- A push goes to 63 people in 7 parts. A sync notice was cut at 40 people; it takes 70 now.
- Names of members are read 50 at a time.
- **Every message, and everyone who reads it, writes to one record of the group.** With 60 people reading at the same moment that would be 60 writes in a second, and Firestore is slow at many writes to one record. In a group of more than 32, the app now spreads "read" over 8 seconds. This is reasoned, not measured: a load test on the dev project should come before the flag is on for many people.
