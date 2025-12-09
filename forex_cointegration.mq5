//+------------------------------------------------------------------+
//|                                        forex_cointegration.mq5 |
//|                      Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <stdlib.mqh>

//--- Input data
input int InpLookback=250;
input double InpEntryThreshold=2.0;
input double InpExitThreshold=0.5;
input double InpTradeSize=10000.0;
string InpFileName="input_prices.csv";
string OutpFileName="output_signals.csv";
//--- Data columns
double P1[]; // EURUSD
double P2[]; // GBPUSD

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
  {
//--- Load data
   if(!LoadData())
     {
      Print("Failed to load data from ", InpFileName);
      return;
     }

//--- Prepare output file
   int file_handle=FileOpen(OutpFileName,FILE_WRITE|FILE_CSV);
   if(file_handle==INVALID_HANDLE)
     {
      Print("Failed to open output file ", OutpFileName, " Error code: ", GetLastError());
      return;
     }
   FileWriteString(file_handle,"P1,P2,Hedge_Ratio_Beta,Spread_ZScore,Trade_Signal,P1_Notional,P2_Notional\n");

//--- Perform calculations and generate signals
   enum PositionState { FLAT, LONG, SHORT };
   PositionState state=FLAT;

   for(int i=0; i<ArraySize(P1); i++)
     {
      if(i < InpLookback-1)
        {
         FileWriteString(file_handle,DoubleToString(P1[i])+","+DoubleToString(P2[i])+",,,\n");
         continue;
        }

      double beta=CalculateBeta(i,InpLookback);
      double spread=CalculateSpread(P1[i],P2[i],beta);
      double zscore=CalculateZScore(spread,i,InpLookback,beta);
      string signal=GenerateSignal(zscore,state);

      double p1_notional=0;
      double p2_notional=0;
      CalculatePositionSizes(signal,beta,p1_notional,p2_notional);

      string line=DoubleToString(P1[i])+","+DoubleToString(P2[i])+","+DoubleToString(beta)+","+DoubleToString(zscore)+","+signal+","+DoubleToString(p1_notional)+","+DoubleToString(p2_notional)+"\n";
      FileWriteString(file_handle,line);
     }

   FileClose(file_handle);
  }

//+------------------------------------------------------------------+
//| Calculate Position Sizes                                         |
//+------------------------------------------------------------------+
void CalculatePositionSizes(string signal, double beta, double &p1_notional, double &p2_notional)
  {
   if(signal=="LONG_SPREAD")
     {
      p1_notional=InpTradeSize;
      p2_notional=-InpTradeSize/beta;
     }
   else if(signal=="SHORT_SPREAD")
     {
      p1_notional=-InpTradeSize;
      p2_notional=InpTradeSize/beta;
     }
  }

//+------------------------------------------------------------------+
//| Generate Signal                                                  |
//+------------------------------------------------------------------+
string GenerateSignal(double zscore, PositionState &state)
  {
   string signal="";

   switch(state)
     {
      case FLAT:
         if(zscore <= -InpEntryThreshold)
           {
            signal="LONG_SPREAD";
            state=LONG;
           }
         else if(zscore >= InpEntryThreshold)
           {
            signal="SHORT_SPREAD";
            state=SHORT;
           }
         break;

      case LONG:
         if(MathAbs(zscore) <= InpExitThreshold)
           {
            signal="EXIT";
            state=FLAT;
           }
         break;

      case SHORT:
         if(MathAbs(zscore) <= InpExitThreshold)
           {
            signal="EXIT";
            state=FLAT;
           }
         break;
     }

   return(signal);
  }

//+------------------------------------------------------------------+
//| Calculate Beta (Hedge Ratio)                                     |
//+------------------------------------------------------------------+
double CalculateBeta(int index, int lookback)
  {
   double sumX=0, sumY=0, sumXY=0, sumX2=0;
   for(int i=index-lookback+1; i<=index; i++)
     {
      double p1_log=MathLog(P1[i]);
      double p2_log=MathLog(P2[i]);

      sumX+=p2_log; // Independent variable
      sumY+=p1_log; // Dependent variable
      sumXY+=p1_log*p2_log;
      sumX2+=p2_log*p2_log;
     }

   double denominator=(lookback*sumX2 - sumX*sumX);
   if(denominator==0) return(0);

   double beta=(lookback*sumXY - sumX*sumY) / denominator;
   return(beta);
  }

//+------------------------------------------------------------------+
//| Calculate Spread                                                 |
//+------------------------------------------------------------------+
double CalculateSpread(double p1, double p2, double beta)
  {
   return(MathLog(p1) - beta*MathLog(p2));
  }

//+------------------------------------------------------------------+
//| Calculate Z-Score                                                |
//+------------------------------------------------------------------+
double CalculateZScore(double spread, int index, int lookback, double beta)
  {
   double sum=0, sumSq=0;

   for(int i=index-lookback+1; i<=index; i++)
     {
      double current_spread=CalculateSpread(P1[i],P2[i],beta);
      sum+=current_spread;
      sumSq+=current_spread*current_spread;
     }

   double mean=sum/lookback;
   double stdDev=MathSqrt((sumSq/lookback) - (mean*mean));

   if(stdDev==0) return(0);

   return((spread-mean)/stdDev);
  }

//+------------------------------------------------------------------+
//| Load data from CSV file                                          |
//+------------------------------------------------------------------+
bool LoadData()
  {
   int file_handle=FileOpen(InpFileName,FILE_READ|FILE_CSV);
   if(file_handle==INVALID_HANDLE)
     {
      Print("Failed to open file ", InpFileName, " Error code: ", GetLastError());
      return(false);
     }

//--- Read file content
   FileReadString(file_handle); // Skip header
   int chunk_size=1000;
   int i=0;

   while(!FileIsEnding(file_handle))
     {
      if(i>=ArraySize(P1))
        {
         ArrayResize(P1,ArraySize(P1)+chunk_size);
         ArrayResize(P2,ArraySize(P2)+chunk_size);
        }

      string line=FileReadString(file_handle);
      string values[];
      StringSplit(line,',',values);

      if(ArraySize(values) >= 2)
        {
         P1[i]=StringToDouble(values[0]);
         P2[i]=StringToDouble(values[1]);
         i++;
        }
     }

   ArrayResize(P1,i);
   ArrayResize(P2,i);

   FileClose(file_handle);
   return(true);
  }
//+------------------------------------------------------------------+
