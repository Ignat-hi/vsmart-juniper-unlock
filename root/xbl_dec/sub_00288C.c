unsigned __int64 __fastcall sub_288C(const char *a1, __int64 a2, __int64 a3)
{
  __int64 v6; // x19
  __int64 v7; // x23
  __int64 v8; // x24
  __int64 v9; // x23
  __int64 v10; // x22
  _QWORD v12[4]; // [xsp+0h] [xbp-C0h] BYREF
  unsigned int v13; // [xsp+2Ch] [xbp-94h] BYREF
  _BYTE v14[8]; // [xsp+30h] [xbp-90h] BYREF
  __int64 v15; // [xsp+38h] [xbp-88h]

  v6 = 0x8000000000000002uLL;
  sub_6D98(v14, 0, 96);
  v13 = 0;
  memset(v12, 0, sizeof(v12));
  if ( a2 != 0 && a1 != nullptr && a3 != 0 )
  {
    v12[3] = a1;
    memset(v12, 0, 24);
    v13 = 4;
    v7 = sub_4600(1542, v12, v14, &v13);
    if ( v7 < 0 )
    {
      sub_5214(0x80000000LL, "read_partition: Failed to get handle (label = %s)\n", a1);
      return v7;
    }
    else if ( v13 < 2 )
    {
      if ( v13 != 0 )
      {
        v8 = v15;
        v9 = (*(_QWORD *)(*(_QWORD *)(v15 + 8) + 24LL) + 1LL) * *(unsigned int *)(*(_QWORD *)(v15 + 8) + 12LL);
        v10 = sub_6D84(v9);
        if ( v10 != 0 )
        {
          v6 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD, __int64, __int64))(v8 + 24))(
                 v8,
                 **(unsigned int **)(v8 + 8),
                 0,
                 v9,
                 v10);
          if ( v6 < 0 )
          {
            sub_5214(0x80000000LL, "read_partition: readblocks was unsuccessful\n");
          }
          else
          {
            sub_4BA8(a2, a3, v10, v9);
            v6 = 0;
          }
          sub_6D94(v10);
        }
        else
        {
          sub_5214(0x80000000LL, "read_partition: cannot allocated memory pool!\n");
          return 0x8000000000000009uLL;
        }
      }
      else
      {
        sub_5214(0x80000000LL, "read_partition: Image partition not found\n");
        return 0x800000000000000EuLL;
      }
    }
    else
    {
      sub_5214(0x80000000LL, "read_partition: Ambiguity in Image partition\n");
    }
  }
  else
  {
    sub_5214(0x80000000LL, "read_partition: Invalid input arguments!\n");
  }
  return v6;
}
