# Focus-Session-Guardian

A blockchain-based deep work management system that protects focus time with intelligent interruption filtering and adaptive scheduling.

## Overview

Focus-Session-Guardian is a smart contract system built on the Stacks blockchain using Clarity. It enables users to establish protected focus periods, configure distraction thresholds, and manage emergency override protocols. The system learns from user behavior to optimize focus durations and provides granular control over notification management during deep work sessions.

## Core Concepts

### Focus Sessions
Protected time blocks where users engage in deep work without interruptions. Each session has:
- Start and end timestamps
- Configurable distraction threshold levels
- Session status tracking (active/completed/interrupted)
- Performance metrics and completion ratings

### Distraction Threshold Management
An adaptive system that:
- Tracks user focus patterns over time
- Automatically adjusts optimal session durations based on historical data
- Allows manual threshold configuration
- Maintains threshold history for analysis

### Emergency Override Protocol
A sophisticated allowlist system that:
- Permits critical notifications from designated principals
- Pattern-based sender recognition
- Configurable override rules per user
- Emergency contact management with priority levels

## Smart Contracts

### distraction-threshold-tuner
Manages focus session parameters and learns optimal durations for each user.

**Key Functions:**
- `initialize-user` - Set up user profile with default thresholds
- `start-focus-session` - Begin a new focus period
- `end-focus-session` - Complete current session with rating
- `adjust-threshold` - Manually modify distraction tolerance
- `get-optimal-duration` - Retrieve recommended session length

### emergency-override-protocol
Controls notification filtering and emergency contact management.

**Key Functions:**
- `add-emergency-contact` - Whitelist critical senders
- `remove-emergency-contact` - Remove contacts from allowlist
- `check-override-allowed` - Verify if sender can interrupt
- `set-priority-level` - Configure contact importance
- `get-active-overrides` - List all permitted senders

## Architecture

### Data Structures

**Focus Sessions:**
```clarity
{
  user: principal,
  session-id: uint,
  start-time: uint,
  end-time: uint,
  threshold-level: uint,
  status: (string-ascii 20),
  completion-rating: (optional uint)
}
```

**Distraction Thresholds:**
```clarity
{
  user: principal,
  current-threshold: uint,
  optimal-duration: uint,
  total-sessions: uint,
  successful-sessions: uint,
  last-updated: uint
}
```

**Emergency Contacts:**
```clarity
{
  user: principal,
  contact: principal,
  priority: uint,
  added-at: uint,
  override-count: uint
}
```

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js 16+ for testing
- Stacks wallet for deployment

### Setup

```bash
# Clone the repository
git clone https://github.com/ubala6484-jpg/Focus-Session-Guardian.git
cd Focus-Session-Guardian

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

## Usage

### Starting a Focus Session

```clarity
(contract-call? .distraction-threshold-tuner start-focus-session u3600 u5)
;; Starts 1-hour session with threshold level 5
```

### Adding Emergency Contact

```clarity
(contract-call? .emergency-override-protocol add-emergency-contact 'SP1234... u10)
;; Adds contact with priority level 10
```

### Checking Override Permission

```clarity
(contract-call? .emergency-override-protocol check-override-allowed tx-sender 'SP5678...)
;; Returns true if sender is allowed to interrupt
```

## Configuration

### Threshold Levels
- **Level 1-3:** High sensitivity, short sessions (15-30 min)
- **Level 4-6:** Medium sensitivity, standard sessions (45-90 min)
- **Level 7-10:** Low sensitivity, extended sessions (2-4 hours)

### Priority Levels
- **1-3:** Low priority (non-critical notifications)
- **4-7:** Medium priority (important but not urgent)
- **8-10:** High priority (emergency contacts only)

## Development

### Project Structure
```
Focus-Session-Guardian/
├── contracts/
│   ├── distraction-threshold-tuner.clar
│   └── emergency-override-protocol.clar
├── tests/
│   ├── distraction-threshold-tuner.test.ts
│   └── emergency-override-protocol.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
└── package.json
```

### Testing

Run comprehensive test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Security Considerations

- All session modifications require sender authentication
- Emergency contacts are user-specific and isolated
- Threshold adjustments are bounded to prevent abuse
- Session data is immutable once completed
- Override permissions are explicitly granted, never assumed

## Roadmap

- [ ] Analytics dashboard for focus pattern visualization
- [ ] Machine learning integration for predictive threshold tuning
- [ ] Team collaboration features for shared focus time
- [ ] Calendar integration for automatic session scheduling
- [ ] Mobile app with native notification management
- [ ] Pomodoro technique integration
- [ ] Focus streak tracking and gamification

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit changes (`git commit -m 'Add amazing feature'`)
4. Push to branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

MIT License - see LICENSE file for details

## Support

For issues, questions, or suggestions:
- Open an issue on GitHub
- Contact: ubala6484-jpg on GitHub

## Acknowledgments

Built with:
- [Clarity](https://clarity-lang.org/) - Smart contract language
- [Clarinet](https://github.com/hirosystems/clarinet) - Development tool
- [Stacks Blockchain](https://www.stacks.co/) - Layer-1 blockchain

---

**Focus-Session-Guardian** - Protecting your deep work, one session at a time.
