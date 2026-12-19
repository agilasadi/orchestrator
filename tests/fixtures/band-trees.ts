const PLUGIN = { plugin: 'coordinator' }

export const EXPANDED_BAND = {
  terminal: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column' },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md'
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'subtle', wrap: 'truncate-end' },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▴', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Order export',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md'
        },
        children: [
          {
            type: 'Button',
            props: {
              key: 'pick:Order export',
              label: '○',
              plain: true,
              dimColor: true
            },
            press: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body' },
                    children: [
                      {
                        type: 'Link',
                        props: { href: 'https://example.com/tickets/42' },
                        children: [
                          {
                            type: 'Text',
                            props: { weight: 'bold' },
                            children: ['Order export']
                          }
                        ]
                      },
                      ','
                    ]
                  }
                ]
              },
              {
                type: 'Box',
                props: {
                  key: 'note',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'subtle', wrap: 'truncate-end' },
                    children: ['approve the CSV columns']
                  }
                ]
              },
              {
                type: 'Button',
                props: {
                  key: 'copy:Order export',
                  label: '⿻',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              gap: 'md',
              flexShrink: 0
            },
            children: [
              {
                type: 'Button',
                props: {
                  key: 'agent-Order export',
                  label: 'agent',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Tier rows',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md'
        },
        children: [
          {
            type: 'Button',
            props: {
              key: 'pick:Tier rows',
              label: '○',
              plain: true,
              dimColor: true
            },
            press: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body', color: 'subtle' },
                    children: [
                      {
                        type: 'Text',
                        props: { weight: 'bold' },
                        children: ['Tier rows']
                      }
                    ]
                  }
                ]
              },
              {
                type: 'Button',
                props: {
                  key: 'copy:Tier rows',
                  label: '⿻',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              gap: 'md',
              flexShrink: 0
            },
            children: [
              {
                type: 'Text',
                props: { size: 'caption', weight: 'regular', color: 'subtle' },
                children: ['Waiting on Zoe']
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: { key: 'list-topics', flexDirection: 'row', flexWrap: 'nowrap', alignItems: 'center', gap: 'md' },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'subtle', wrap: 'truncate-end' },
                    children: ['Active topics']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-topics', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: { key: 'list-releases', flexDirection: 'row', flexWrap: 'nowrap', alignItems: 'center', gap: 'md' },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'subtle', wrap: 'truncate-end' },
                    children: ['Releases']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-releases', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
  desktop: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column', rowGap: 'xs' },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md',
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: {
                      size: 'caption',
                      color: 'inactive',
                      wrap: 'truncate-end'
                    },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▴', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Order export',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md',
          paddingY: 1 / 15.5
        },
        hover: { backgroundColor: 'rgba(255,255,255,0.04)' },
        children: [
          {
            type: 'Client',
            props: {
              key: 'pick:Order export',
              module: 'hooks/pressable-text.tsx',
              props: { text: '○', color: 'inactive', size: 'body' }
            },
            client: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body' },
                    children: [
                      {
                        type: 'Link',
                        props: { href: 'https://example.com/tickets/42' },
                        children: [
                          {
                            type: 'Text',
                            props: { weight: 'bold', bold: true },
                            children: ['Order export']
                          }
                        ]
                      },
                      ','
                    ]
                  }
                ]
              },
              {
                type: 'Box',
                props: {
                  key: 'note',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Client',
                    props: {
                      key: 'copy:Order export',
                      module: 'hooks/pressable-text.tsx',
                      props: {
                        text: 'approve the CSV columns',
                        color: 'inactive',
                        size: 'caption'
                      },
                      width: '100%'
                    },
                    client: { plugin: 'coordinator' }
                  }
                ]
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              gap: 'md',
              flexShrink: 0
            },
            children: [
              {
                type: 'Button',
                props: {
                  key: 'agent-Order export',
                  label: 'agent',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Tier rows',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md',
          paddingY: 1 / 15.5
        },
        hover: { backgroundColor: 'rgba(255,255,255,0.04)' },
        children: [
          {
            type: 'Client',
            props: {
              key: 'pick:Tier rows',
              module: 'hooks/pressable-text.tsx',
              props: { text: '○', color: 'inactive', size: 'body' }
            },
            client: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body', color: 'inactive' },
                    children: [
                      {
                        type: 'Text',
                        props: { weight: 'bold', bold: true },
                        children: ['Tier rows']
                      }
                    ]
                  }
                ]
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              gap: 'md',
              flexShrink: 0
            },
            children: [
              {
                type: 'Text',
                props: {
                  size: 'caption',
                  weight: 'regular',
                  color: 'inactive'
                },
                children: ['Waiting on Zoe']
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: { key: 'list-topics', flexDirection: 'row', flexWrap: 'nowrap', alignItems: 'center', gap: 'md', paddingY: 1 / 15.5 },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'inactive', wrap: 'truncate-end' },
                    children: ['Active topics']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-topics', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: { key: 'list-releases', flexDirection: 'row', flexWrap: 'nowrap', alignItems: 'center', gap: 'md', paddingY: 1 / 15.5 },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'inactive', wrap: 'truncate-end' },
                    children: ['Releases']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-releases', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
  vscode: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column', rowGap: 0 },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0,
              columnGap: 1,
              rowGap: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: {
                      size: 'caption',
                      color: 'inactive',
                      wrap: 'truncate-end'
                    },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▴', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Order export',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        hover: { backgroundColor: 'rgba(255,255,255,0.04)' },
        children: [
          {
            type: 'Button',
            props: {
              key: 'pick:Order export',
              label: '○',
              plain: true,
              dimColor: true
            },
            press: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0,
              columnGap: 1,
              rowGap: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body' },
                    children: [
                      {
                        type: 'Link',
                        props: { href: 'https://example.com/tickets/42' },
                        children: [
                          {
                            type: 'Text',
                            props: { weight: 'bold', bold: true },
                            children: ['Order export']
                          }
                        ]
                      },
                      ','
                    ]
                  }
                ]
              },
              {
                type: 'Box',
                props: {
                  key: 'note',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: {
                      size: 'caption',
                      color: 'inactive',
                      wrap: 'truncate-end'
                    },
                    children: ['approve the CSV columns']
                  }
                ]
              },
              {
                type: 'Button',
                props: {
                  key: 'copy:Order export',
                  label: '⿻',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              flexShrink: 0,
              columnGap: 2,
              rowGap: 1
            },
            children: [
              {
                type: 'Button',
                props: {
                  key: 'agent-Order export',
                  label: 'agent',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'goal-Tier rows',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        hover: { backgroundColor: 'rgba(255,255,255,0.04)' },
        children: [
          {
            type: 'Button',
            props: {
              key: 'pick:Tier rows',
              label: '○',
              plain: true,
              dimColor: true
            },
            press: { plugin: 'coordinator' }
          },
          {
            type: 'Box',
            props: {
              key: 'title',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0,
              columnGap: 1,
              rowGap: 0
            },
            children: [
              {
                type: 'Box',
                props: { key: 'name', flexShrink: 0 },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'body', color: 'inactive' },
                    children: [
                      {
                        type: 'Text',
                        props: { weight: 'bold', bold: true },
                        children: ['Tier rows']
                      }
                    ]
                  }
                ]
              },
              {
                type: 'Button',
                props: {
                  key: 'copy:Tier rows',
                  label: '⿻',
                  plain: true,
                  dimColor: true
                },
                press: { plugin: 'coordinator' }
              }
            ]
          },
          {
            type: 'Box',
            props: {
              key: 'end',
              flexDirection: 'row',
              alignItems: 'center',
              flexShrink: 0,
              columnGap: 2,
              rowGap: 1
            },
            children: [
              {
                type: 'Text',
                props: {
                  size: 'caption',
                  weight: 'regular',
                  color: 'inactive'
                },
                children: ['Waiting on Zoe']
              }
            ]
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'list-topics',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'inactive', wrap: 'truncate-end' },
                    children: ['Active topics']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-topics', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      },
      {
        type: 'Box',
        props: {
          key: 'list-releases',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: { key: 'title', flexDirection: 'row', flexGrow: 1, flexShrink: 1, minWidth: 0 },
            children: [
              {
                type: 'Box',
                props: { key: 'text', flexShrink: 1, minWidth: 0, overflow: 'hidden' },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'inactive', wrap: 'truncate-end' },
                    children: ['Releases']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'open:list-releases', label: 'open', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
}

export const FOLDED_BAND = {
  terminal: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column' },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md'
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: { size: 'caption', color: 'subtle', wrap: 'truncate-end' },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▾', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
  desktop: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column' },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          gap: 'md',
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              gap: 'sm',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: {
                      size: 'caption',
                      color: 'inactive',
                      wrap: 'truncate-end'
                    },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▾', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
  vscode: {
    type: 'Box',
    props: { key: 'goals', flexDirection: 'column' },
    children: [
      {
        type: 'Box',
        props: {
          key: 'header',
          flexDirection: 'row',
          flexWrap: 'nowrap',
          alignItems: 'center',
          columnGap: 2,
          rowGap: 1,
          paddingY: 1 / 15.5
        },
        children: [
          {
            type: 'Box',
            props: {
              key: 'lead',
              flexDirection: 'row',
              flexWrap: 'nowrap',
              alignItems: 'center',
              flexGrow: 1,
              flexShrink: 1,
              minWidth: 0,
              columnGap: 1,
              rowGap: 0
            },
            children: [
              {
                type: 'Box',
                props: {
                  key: 'summary',
                  flexShrink: 1,
                  minWidth: 0,
                  overflow: 'hidden'
                },
                children: [
                  {
                    type: 'Text',
                    props: {
                      size: 'caption',
                      color: 'inactive',
                      wrap: 'truncate-end'
                    },
                    children: ['1 need you · 1 waiting']
                  }
                ]
              }
            ]
          },
          {
            type: 'Button',
            props: { key: 'fold', label: '▾', plain: true, dimColor: true },
            press: { plugin: 'coordinator' }
          }
        ]
      }
    ],
    part: PLUGIN
  },
}
