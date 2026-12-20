__int64 __fastcall sub_3EB0C(__int64 a1, unsigned __int8 a2)
{
  __int64 v2; // x20
  __int64 v4; // x0
  __int64 v5; // x24
  _QWORD *v6; // x19
  unsigned __int64 v7; // x21
  __int64 v8; // x2
  __int64 v9; // x25
  __int64 v10; // x23
  __int64 v11; // x22
  __int64 v12; // x0
  __int64 v14; // x0

  v4 = sub_40658(a1);
  v5 = *(_QWORD *)v4;
  v6 = (_QWORD *)v4;
  v7 = 0x8000000000000002uLL;
  v8 = *(_QWORD *)v4 - 16LL;
  *(_QWORD *)v4 = v8;
  v9 = qword_571A8;
  *(_QWORD *)(v5 - 8) = qword_571A8;
  if ( v2 != 0 && a2 != 0 )
  {
    v4 = sub_40660(qword_56070, 0, v8);
    v7 = v4;
    if ( (v4 & 0x8000000000000000uLL) == 0 )
    {
      v10 = a2;
      v4 = sub_1D14(a2);
      if ( v4 != 0 )
      {
        v11 = v4;
        v12 = (*(__int64 (**)(void))(*(_QWORD *)(v5 - 16) + 8LL))();
        if ( v12 < 0 )
        {
          v7 = v12;
        }
        else
        {
          sub_40668(v2, v11, v10);
          v7 = 0;
        }
        v4 = sub_1D3C(v11);
      }
    }
  }
  if ( v9 == *(_QWORD *)(v5 - 8) )
  {
    *v6 = v5;
    return v7;
  }
  else
  {
    v14 = sub_D774(v4);
    return sub_3EC08(v14);
  }
}
