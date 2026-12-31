#!/usr/bin/env python3
"""Write one short Base learning note for today (Asia/Dhaka).

Used by the daily GitHub Actions workflow in this repository so the
note is pushed every day without anyone needing to be present.
If today's note already exists, this script changes nothing.
"""

from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

TOPICS = [
    ("What is a rollup?",
     "A rollup processes many transactions on a Layer 2 network, bundles them together, and posts the data back to Ethereum. Base is an optimistic rollup. Users get cheaper and faster transactions, while Ethereum still provides the security underneath."),
    ("Gas fees on Base",
     "Every transaction on Base pays a small fee in ETH, called gas. The fee covers running the transaction on Layer 2 and posting its data to Ethereum. Because many transactions share that Ethereum cost, each one is much cheaper than on mainnet."),
    ("Bridges between Ethereum and Base",
     "A bridge moves assets between Ethereum and Base. Depositing locks or records the asset on one side and makes it available on the other. Always use the official bridge links and check the network in your wallet before confirming."),
    ("Wallets and addresses",
     "A wallet holds the keys that control an address. The address is public and safe to share for receiving funds. The private key and seed phrase are secret: anyone who has them controls the wallet completely."),
    ("Seed phrase safety",
     "A seed phrase is the master backup of a wallet. Never type it into a website, never send it to anyone, and never store it in a photo or chat. Real support teams will never ask for it."),
    ("What is a smart contract?",
     "A smart contract is a program stored on a blockchain. Once deployed, it runs exactly as written when someone calls it. Apps on Base use smart contracts for swaps, lending, games, and many other things."),
    ("Solidity basics",
     "Solidity is the main programming language for Ethereum and Base smart contracts. A simple contract can store a number, remember its owner, and let only the owner change the number. Small contracts like this are a good first practice project."),
    ("ERC-20 tokens",
     "ERC-20 is the standard for fungible tokens, where every unit is the same as another. USDC on Base follows this standard. Wallets and apps can handle any ERC-20 token the same way because the interface is shared."),
    ("NFTs and ERC-721",
     "ERC-721 is the standard for non-fungible tokens, or NFTs. Each token has its own ID, so one NFT is not interchangeable with another. They are used for collectibles, memberships, tickets, and game items."),
    ("What is DeFi?",
     "DeFi means financial apps built with smart contracts instead of a bank or company in the middle. On Base you can swap tokens, provide liquidity, or lend assets. The contracts are open, but the risks are also yours to understand."),
    ("The sequencer",
     "On Base, the sequencer collects transactions, orders them, and publishes batches to Ethereum. It is why confirmations feel fast. If the sequencer is down, transactions wait, but funds still sit safely in the contracts."),
    ("Base Sepolia testnet",
     "Base Sepolia is the test network for Base. Developers use free test ETH there to try contracts before real money is involved. Breaking things on a testnet costs nothing, which makes it the right place to learn."),
    ("Reading Basescan",
     "Basescan is a block explorer for Base. Paste a transaction hash or wallet address to see what happened: the status, the fee, the tokens moved, and the contract that was called. It is the first place to check when something looks wrong."),
    ("Testnet faucets",
     "A faucet gives small amounts of free test ETH for a testnet like Base Sepolia. Faucets exist so developers can pay test gas fees. Test ETH has no real value and should never be bought."),
    ("Life of a transaction",
     "When you send a transaction on Base, your wallet signs it, the sequencer includes it in a batch, and the batch data is posted to Ethereum. Your wallet shows success quickly, and the Ethereum posting makes it final."),
    ("Blocks explained",
     "A block is a bundle of transactions recorded together. Each block points to the one before it, forming the chain. On Base, blocks arrive about every two seconds, which is why the network feels quick."),
    ("The EVM",
     "The Ethereum Virtual Machine, or EVM, is the computer that runs smart contracts. Base is EVM-compatible, so contracts and tools built for Ethereum work on Base with little or no change."),
    ("Account abstraction",
     "Account abstraction makes wallets smarter. Instead of a plain key, an account can be a smart contract with rules, like recovery by trusted contacts or paying gas in another token. It makes wallets feel more like normal apps."),
    ("Paymasters",
     "A paymaster is a service that can pay gas fees for users. An app can use one so new users can try it without holding ETH first. The app decides which transactions it is willing to sponsor."),
    ("Basenames",
     "A Basename is a readable name for an address on Base, like a username instead of a long hex string. It makes sending funds and finding people onchain easier and less error-prone."),
    ("USDC on Base",
     "USDC is a dollar stablecoin issued by Circle, and the version on Base is native, not a bridged copy. It is widely used for payments and DeFi because its value stays close to one dollar."),
    ("Liquidity pools",
     "A liquidity pool is a smart contract holding two tokens that people can swap between. Liquidity providers deposit both tokens and earn a share of swap fees. Prices move automatically based on the pool balance."),
    ("Slippage",
     "Slippage is the difference between the price you expect and the price you actually get in a swap. It happens when the pool price moves before your transaction lands. Wallets let you set a maximum slippage you accept."),
    ("Token approvals",
     "Before an app can spend your ERC-20 tokens, you approve it. An unlimited approval is convenient but risky if that contract is ever exploited. Approving only the amount you need is the safer habit."),
    ("Revoking approvals",
     "Old token approvals stay active until you revoke them. Checking and removing approvals you no longer use is simple wallet hygiene, like changing a password you shared too widely."),
    ("Layer 2 vs sidechain",
     "A Layer 2 like Base posts its data to Ethereum and inherits Ethereum security. A sidechain runs its own validators and its own security. The difference matters when something goes wrong."),
    ("Data availability",
     "For a rollup to be secure, the transaction data must be available so anyone can check the state. Base posts this data to Ethereum, using blobs introduced by the Cancun upgrade to keep costs low."),
    ("Optimistic rollups and fraud proofs",
     "Optimistic rollups assume batches are correct unless someone challenges them with a fraud proof during a waiting window. Withdrawals to Ethereum wait for that window, which is why they take about seven days."),
    ("Finality",
     "Finality is the point where a transaction cannot be reversed. On Base your transaction is confirmed by the sequencer in seconds, and it becomes fully final once the batch is settled on Ethereum."),
    ("MEV basics",
     "MEV is value that can be extracted by ordering transactions in a block, for example by trading ahead of a large swap. Fast, cheap networks and good wallet settings reduce how much this affects ordinary users."),
]


def main() -> None:
    today = datetime.now(ZoneInfo("Asia/Dhaka")).date()
    path = Path("notes") / f"{today.isoformat()}.md"
    if path.exists():
        print(f"{path} already exists, nothing to do.")
        return

    title, body = TOPICS[today.toordinal() % len(TOPICS)]
    pretty = today.strftime("%B %-d, %Y") if hasattr(today, "strftime") else str(today)
    try:
        pretty = today.strftime("%B %-d, %Y")
    except ValueError:
        pretty = today.strftime("%B %d, %Y")

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        f"# Base Learning Note: {pretty}\n\n## {title}\n\n{body}\n\n"
        "## Today's takeaway\n\n"
        "Small notes every day build real understanding over time.\n",
        encoding="utf-8",
    )
    print(f"Wrote {path}: {title}")


if __name__ == "__main__":
    main()
