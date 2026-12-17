export interface BrandIconMeta {
  key: string;
  name: string;
  color: string;
  aliases: string[];
  domains: string[];
}

export const LETTER_ICON_KEY: string = 'letter';

/**
 * Curated offline brand icon catalog (57 high-frequency MFA services).
 * Ordered with more specific brands before broader ones (e.g. googlecloud/gemini before google).
 */
export const BRAND_ICON_CATALOG: BrandIconMeta[] = [
  // AI & LLM
  {
    key: 'openai',
    name: 'OpenAI',
    color: '#10A37F',
    aliases: ['openai', 'chatgpt', 'gpt'],
    domains: ['openai.com', 'chatgpt.com']
  },
  {
    key: 'anthropic',
    name: 'Claude',
    color: '#D97757',
    aliases: ['anthropic', 'claude'],
    domains: ['anthropic.com', 'claude.ai']
  },
  {
    key: 'gemini',
    name: 'Gemini',
    color: '#4285F4',
    aliases: ['gemini', 'google gemini', 'googlegemini'],
    domains: ['gemini.google.com']
  },
  {
    key: 'huggingface',
    name: 'Hugging Face',
    color: '#F59E0B',
    aliases: ['huggingface', 'hugging face'],
    domains: ['huggingface.co']
  },

  // Cloud & Infra (specific before general)
  {
    key: 'aliyun',
    name: '阿里云',
    color: '#FF6A00',
    aliases: ['aliyun', 'alibaba cloud', 'alibabacloud', 'alibaba', '阿里云', '阿里'],
    domains: ['aliyun.com', 'alibabacloud.com', 'alibaba.com']
  },
  {
    key: 'tencent',
    name: '腾讯云 / QQ',
    color: '#006EFF',
    aliases: ['tencent', 'qcloud', 'qq', '腾讯云', '腾讯'],
    domains: ['qq.com', 'tencent.com', 'cloud.tencent.com']
  },
  {
    key: 'huawei',
    name: '华为云',
    color: '#CF0A2C',
    aliases: ['huawei', 'huaweicloud', 'harmony', '华为', '华为云'],
    domains: ['huawei.com', 'huaweicloud.com']
  },
  {
    key: 'aws',
    name: 'AWS',
    color: '#FF9900',
    aliases: ['aws', 'amazon web services', 'amazon', '亚马逊'],
    domains: ['amazon.com', 'aws.amazon.com']
  },
  {
    key: 'googlecloud',
    name: 'Google Cloud',
    color: '#4285F4',
    aliases: ['google cloud', 'googlecloud', 'gcp', '谷歌云'],
    domains: ['cloud.google.com']
  },
  {
    key: 'cloudflare',
    name: 'Cloudflare',
    color: '#F38020',
    aliases: ['cloudflare', 'cf'],
    domains: ['cloudflare.com']
  },
  {
    key: 'digitalocean',
    name: 'DigitalOcean',
    color: '#0080FF',
    aliases: ['digitalocean', 'digital ocean'],
    domains: ['digitalocean.com']
  },
  {
    key: 'oracle',
    name: 'Oracle',
    color: '#C74634',
    aliases: ['oracle', 'oci', '甲骨文'],
    domains: ['oracle.com']
  },
  {
    key: 'vultr',
    name: 'Vultr',
    color: '#007BFC',
    aliases: ['vultr'],
    domains: ['vultr.com']
  },
  {
    key: 'hetzner',
    name: 'Hetzner',
    color: '#D50C2D',
    aliases: ['hetzner'],
    domains: ['hetzner.com', 'hetzner.de']
  },
  {
    key: 'synology',
    name: '群晖',
    color: '#0070C0',
    aliases: ['synology', 'dsm', '群晖'],
    domains: ['synology.com']
  },
  {
    key: 'tailscale',
    name: 'Tailscale',
    color: '#242424',
    aliases: ['tailscale'],
    domains: ['tailscale.com']
  },

  // Dev & Code
  {
    key: 'github',
    name: 'GitHub',
    color: '#24292F',
    aliases: ['github', 'gh'],
    domains: ['github.com']
  },
  {
    key: 'gitlab',
    name: 'GitLab',
    color: '#FC6D26',
    aliases: ['gitlab'],
    domains: ['gitlab.com']
  },
  {
    key: 'bitbucket',
    name: 'Bitbucket',
    color: '#0052CC',
    aliases: ['bitbucket', 'atlassian', 'jira'],
    domains: ['bitbucket.org', 'atlassian.com']
  },
  {
    key: 'gitee',
    name: 'Gitee',
    color: '#C71D23',
    aliases: ['gitee', '码云'],
    domains: ['gitee.com']
  },
  {
    key: 'docker',
    name: 'Docker',
    color: '#2496ED',
    aliases: ['docker', 'dockerhub'],
    domains: ['docker.com']
  },
  {
    key: 'npm',
    name: 'npm',
    color: '#CB3837',
    aliases: ['npm', 'npmjs'],
    domains: ['npmjs.com']
  },
  {
    key: 'vercel',
    name: 'Vercel',
    color: '#111827',
    aliases: ['vercel', 'zeit'],
    domains: ['vercel.com']
  },
  {
    key: 'jetbrains',
    name: 'JetBrains',
    color: '#18181B',
    aliases: ['jetbrains', 'intellij', 'pycharm', 'webstorm'],
    domains: ['jetbrains.com']
  },
  {
    key: 'supabase',
    name: 'Supabase',
    color: '#3ECF8E',
    aliases: ['supabase'],
    domains: ['supabase.com']
  },
  {
    key: 'sentry',
    name: 'Sentry',
    color: '#362D59',
    aliases: ['sentry'],
    domains: ['sentry.io']
  },

  // Tech Giants & Mail
  {
    key: 'google',
    name: 'Google',
    color: '#4285F4',
    aliases: ['google', 'gmail', 'youtube', '谷歌'],
    domains: ['gmail.com', 'google.com', 'googlemail.com']
  },
  {
    key: 'microsoft',
    name: 'Microsoft',
    color: '#0078D4',
    aliases: ['microsoft', 'azure', 'outlook', 'hotmail', 'office365', 'xbox', '微软'],
    domains: ['microsoft.com', 'outlook.com', 'hotmail.com', 'live.com', 'msn.com']
  },
  {
    key: 'apple',
    name: 'Apple',
    color: '#1D1D1F',
    aliases: ['apple', 'icloud', '苹果'],
    domains: ['icloud.com', 'apple.com', 'me.com']
  },
  {
    key: 'proton',
    name: 'Proton',
    color: '#6D4AFF',
    aliases: ['proton', 'protonmail', 'protonvpn'],
    domains: ['proton.me', 'protonmail.com', 'pm.me']
  },
  {
    key: 'baidu',
    name: '百度',
    color: '#2932E1',
    aliases: ['baidu', '百度'],
    domains: ['baidu.com']
  },
  {
    key: 'netease',
    name: '网易',
    color: '#D43C33',
    aliases: ['netease', '163', '126', '网易'],
    domains: ['163.com', '126.com', 'netease.com', 'yeah.net']
  },

  // Social & Productivity
  {
    key: 'wechat',
    name: '微信',
    color: '#07C160',
    aliases: ['wechat', 'weixin', '微信', '企业微信', '企微'],
    domains: ['weixin.qq.com', 'wechat.com']
  },
  {
    key: 'dingtalk',
    name: '钉钉',
    color: '#0089FF',
    aliases: ['dingtalk', 'dingding', '钉钉'],
    domains: ['dingtalk.com']
  },
  {
    key: 'feishu',
    name: '飞书 / 字节',
    color: '#3370FF',
    aliases: ['feishu', 'lark', 'bytedance', 'volcengine', '飞书', '字节', '火山引擎'],
    domains: ['feishu.cn', 'larksuite.com', 'bytedance.com']
  },
  {
    key: 'discord',
    name: 'Discord',
    color: '#5865F2',
    aliases: ['discord'],
    domains: ['discord.com']
  },
  {
    key: 'telegram',
    name: 'Telegram',
    color: '#26A5E4',
    aliases: ['telegram', 'tg', '电报'],
    domains: ['telegram.org', 't.me']
  },
  {
    key: 'x',
    name: 'X / Twitter',
    color: '#111827',
    aliases: ['twitter', 'x', '推特'],
    domains: ['x.com', 'twitter.com']
  },
  {
    key: 'slack',
    name: 'Slack',
    color: '#4A154B',
    aliases: ['slack'],
    domains: ['slack.com']
  },
  {
    key: 'notion',
    name: 'Notion',
    color: '#191919',
    aliases: ['notion'],
    domains: ['notion.so', 'notion.site']
  },
  {
    key: 'figma',
    name: 'Figma',
    color: '#F24E1E',
    aliases: ['figma'],
    domains: ['figma.com']
  },
  {
    key: 'reddit',
    name: 'Reddit',
    color: '#FF4500',
    aliases: ['reddit'],
    domains: ['reddit.com']
  },
  {
    key: 'facebook',
    name: 'Facebook',
    color: '#1877F2',
    aliases: ['facebook', 'meta', 'fb', '脸书'],
    domains: ['facebook.com', 'meta.com']
  },
  {
    key: 'instagram',
    name: 'Instagram',
    color: '#E4405F',
    aliases: ['instagram', 'ins', 'ig'],
    domains: ['instagram.com']
  },
  {
    key: 'linkedin',
    name: 'LinkedIn',
    color: '#0A66C2',
    aliases: ['linkedin', '领英'],
    domains: ['linkedin.com']
  },
  {
    key: 'dropbox',
    name: 'Dropbox',
    color: '#0061FF',
    aliases: ['dropbox'],
    domains: ['dropbox.com']
  },

  // Gaming
  {
    key: 'steam',
    name: 'Steam',
    color: '#171A21',
    aliases: ['steam', 'valve'],
    domains: ['steampowered.com', 'steamcommunity.com']
  },
  {
    key: 'epicgames',
    name: 'Epic Games',
    color: '#2A2A2A',
    aliases: ['epic', 'epicgames', 'epic games'],
    domains: ['epicgames.com']
  },
  {
    key: 'nintendo',
    name: '任天堂',
    color: '#E60012',
    aliases: ['nintendo', 'switch', '任天堂'],
    domains: ['nintendo.com']
  },
  {
    key: 'playstation',
    name: 'PlayStation',
    color: '#003791',
    aliases: ['playstation', 'psn', 'sony', '索尼'],
    domains: ['playstation.com', 'sony.com']
  },

  // Finance, Crypto & Security
  {
    key: 'paypal',
    name: 'PayPal',
    color: '#003087',
    aliases: ['paypal', '贝宝'],
    domains: ['paypal.com']
  },
  {
    key: 'stripe',
    name: 'Stripe',
    color: '#635BFF',
    aliases: ['stripe'],
    domains: ['stripe.com']
  },
  {
    key: 'binance',
    name: '币安',
    color: '#F0B90B',
    aliases: ['binance', '币安'],
    domains: ['binance.com']
  },
  {
    key: 'okx',
    name: 'OKX',
    color: '#111827',
    aliases: ['okx', 'okex', '欧易'],
    domains: ['okx.com', 'okex.com']
  },
  {
    key: 'coinbase',
    name: 'Coinbase',
    color: '#0052FF',
    aliases: ['coinbase'],
    domains: ['coinbase.com']
  },
  {
    key: 'bitwarden',
    name: 'Bitwarden',
    color: '#175DDC',
    aliases: ['bitwarden', 'vaultwarden'],
    domains: ['bitwarden.com']
  },
  {
    key: 'onepassword',
    name: '1Password',
    color: '#0572EC',
    aliases: ['1password', 'onepassword'],
    domains: ['1password.com']
  }
];

function isAsciiAlphaNum(ch: string): boolean {
  const code: number = ch.charCodeAt(0);
  return (
    (code >= 48 && code <= 57) ||
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122)
  );
}

function isPureAscii(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (text.charCodeAt(i) > 127) {
      return false;
    }
  }
  return true;
}

function matchesAliasInText(lowerText: string, alias: string): boolean {
  if (lowerText.length === 0 || alias.length === 0) {
    return false;
  }

  // Short ASCII aliases (<= 3 chars, like 'x', 'qq', 'cf', 'tg', 'aws', 'npm', 'okx', 'ins', '163')
  // require token boundaries to avoid false positives (e.g. 'example' matching 'x')
  if (alias.length <= 3 && isPureAscii(alias)) {
    let searchFrom: number = 0;
    while (searchFrom < lowerText.length) {
      const idx: number = lowerText.indexOf(alias, searchFrom);
      if (idx === -1) {
        return false;
      }
      const beforeOk: boolean = idx === 0 || !isAsciiAlphaNum(lowerText.charAt(idx - 1));
      const endIdx: number = idx + alias.length;
      const afterOk: boolean = endIdx >= lowerText.length || !isAsciiAlphaNum(lowerText.charAt(endIdx));
      if (beforeOk && afterOk) {
        return true;
      }
      searchFrom = idx + 1;
    }
    return false;
  }

  return lowerText.indexOf(alias) !== -1;
}

function extractEmailDomain(accountName: string): string {
  const atIdx: number = accountName.lastIndexOf('@');
  if (atIdx === -1 || atIdx >= accountName.length - 1) {
    return '';
  }
  return accountName.substring(atIdx + 1).trim().toLowerCase();
}

export function findBrandIconByKey(key: string): BrandIconMeta | null {
  const clean: string = key.trim().toLowerCase();
  if (clean.length === 0) {
    return null;
  }
  for (let i = 0; i < BRAND_ICON_CATALOG.length; i++) {
    if (BRAND_ICON_CATALOG[i].key === clean) {
      return BRAND_ICON_CATALOG[i];
    }
  }
  return null;
}

export function autoDetectBrandIcon(issuer: string, accountName: string): BrandIconMeta | null {
  const lowerIssuer: string = issuer.trim().toLowerCase();
  const lowerAccount: string = accountName.trim().toLowerCase();

  // Pass 1: Match issuer against brand aliases (most reliable)
  if (lowerIssuer.length > 0) {
    for (let i = 0; i < BRAND_ICON_CATALOG.length; i++) {
      const brand: BrandIconMeta = BRAND_ICON_CATALOG[i];
      for (let j = 0; j < brand.aliases.length; j++) {
        if (matchesAliasInText(lowerIssuer, brand.aliases[j])) {
          return brand;
        }
      }
    }
  }

  // Pass 2: Match accountName against brand aliases (skip email domain part first if issuer empty)
  if (lowerAccount.length > 0) {
    const emailDomain: string = extractEmailDomain(lowerAccount);
    if (emailDomain.length > 0) {
      for (let i = 0; i < BRAND_ICON_CATALOG.length; i++) {
        const brand: BrandIconMeta = BRAND_ICON_CATALOG[i];
        for (let j = 0; j < brand.domains.length; j++) {
          const d: string = brand.domains[j];
          if (emailDomain === d || emailDomain.endsWith(`.${d}`)) {
            return brand;
          }
        }
      }
    }

    for (let i = 0; i < BRAND_ICON_CATALOG.length; i++) {
      const brand: BrandIconMeta = BRAND_ICON_CATALOG[i];
      for (let j = 0; j < brand.aliases.length; j++) {
        if (matchesAliasInText(lowerAccount, brand.aliases[j])) {
          return brand;
        }
      }
    }
  }

  return null;
}

export function resolveAccountBrandIcon(
  issuer: string,
  accountName: string,
  customIconKey?: string
): BrandIconMeta | null {
  const custom: string = (customIconKey ?? '').trim().toLowerCase();
  if (custom === LETTER_ICON_KEY) {
    return null;
  }
  if (custom.length > 0) {
    const found: BrandIconMeta | null = findBrandIconByKey(custom);
    if (found !== null) {
      return found;
    }
  }
  return autoDetectBrandIcon(issuer, accountName);
}

export function searchBrandIcons(keyword: string): BrandIconMeta[] {
  const kw: string = keyword.trim().toLowerCase();
  if (kw.length === 0) {
    return BRAND_ICON_CATALOG;
  }
  const results: BrandIconMeta[] = [];
  for (let i = 0; i < BRAND_ICON_CATALOG.length; i++) {
    const brand: BrandIconMeta = BRAND_ICON_CATALOG[i];
    if (brand.name.toLowerCase().indexOf(kw) !== -1 || brand.key.indexOf(kw) !== -1) {
      results.push(brand);
      continue;
    }
    let matched: boolean = false;
    for (let j = 0; j < brand.aliases.length; j++) {
      if (brand.aliases[j].indexOf(kw) !== -1) {
        matched = true;
        break;
      }
    }
    if (matched) {
      results.push(brand);
    }
  }
  return results;
}
